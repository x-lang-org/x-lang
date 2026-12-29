// X stage1 runtime-core pure-X deterministic OS/process/environment model
// (module stage1_xrt_os)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X model
// of the `_runtime_os_*` and `_runtime_process_*` primitive families from
// `compiler/lib/runtime_source.ml`.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_os_smoke.x`.  It performs NO real OS, process,
// filesystem, environment, clock, or signal operations, does not replace any
// C symbol, and does not change the compiler or runtime.
//
// Design constraints:
//   - Pure X source only.  Imports `bytes` (the Bytes boundary type),
//     `stage1_xrt` (shared Stage1XrtError helpers, byte_at, string_to_bytes,
//     growable buffer, i64 formatting), and `stage1_xrt_time` (only for the
//     dependency-injected `Stage1XrtTimeClock` callback record).  No
//     `_runtime_*` builtin is called anywhere in this module.
//   - Deterministic: all state lives in an explicit `Stage1XrtOsState` value
//     passed by the caller (mutable where an operation changes it).  There is
//     no global mutable state, no hash-map ordering, no host environment, no
//     real clock, no randomness, no locale, and no thread state.  Every
//     result depends only on the call sequence and the caller-supplied clock
//     and child-behavior callbacks.
//   - No panics: invalid arguments, invalid handles, state transitions,
//     modeled size limits, and integer overflow return `Result.error` with a
//     deterministic `Stage1XrtOsError` (kind + runtime-style status code +
//     message prefixed `stage1_xrt_os: `).
//   - Single-threaded: callers must mutate state only through this API.
//
// Error categories and status mapping:
//   `Stage1XrtOsError.status` follows the runtime convention (0 is success and
//   is never stored; any non-zero status is `ErrorKind` code + 1, see
//   `stdlib/core/lang/errors.x` and `x_rt_status_from_errno`):
//
//     kind                          status   typical model cause
//     ----------------------------  -------  ---------------------------------
//     os_not_found                  1        reserved (no lookup errors)
//     os_permission_denied          2        reserved (no permission model)
//     os_already_exists             3        reserved
//     os_invalid_input              4        bad name/path/argument/flag/pid
//     os_invalid_data               5        child behavior returned bad exit
//     os_out_of_range               6        size/limit/overflow/exhaustion
//     os_unsupported                7        unmodeled operation (shell)
//     os_interrupted                8        reserved
//     os_would_block                9        reserved (reads never block)
//     os_io_failure                 10       too many child processes, child
//                                             stdin closed after exit
//     os_invalid_state              11       invalid process handle, wrong
//                                             process state, bad env case mode
//     os_other                      12       reserved
//
// Runtime mapping table (all entries wired through the pure-X runtime assembly, Round 3).  Model functions
// take `state` explicitly; runtime functions use host state implicitly.
// Where the model differs, the difference is called out below and in
// "Simulation limits".
//
//   C runtime primitive                        pure-X model
//   -----------------------------------------  ----------------------------------------
//   _runtime_os_program_name()                 stage1_xrt_os.program_name(state)
//   _runtime_os_arguments()                    stage1_xrt_os.arguments(state)
//   _runtime_os_environment(name)              stage1_xrt_os.environment(state, name)
//   _runtime_os_set_environment(name, value)   stage1_xrt_os.set_environment(state, name, value)
//   _runtime_os_remove_environment(name)       stage1_xrt_os.remove_environment(state, name)
//   _runtime_os_current_directory()            stage1_xrt_os.current_directory(state)
//   _runtime_os_change_directory(path)         stage1_xrt_os.change_directory(state, path)
//   _runtime_os_home_directory()               stage1_xrt_os.home_directory(state)
//   _runtime_os_executable_path()              stage1_xrt_os.executable_path(state)
//   _runtime_os_process_id()                   stage1_xrt_os.process_id(state)
//   _runtime_os_platform_info()                not modeled (no host platform probe)
//   _runtime_os_exit(code)                     not modeled (a model cannot exit)
//   _runtime_os_hostname()                     stage1_xrt_os.hostname(state)
//   _runtime_os_parent_process_id()            stage1_xrt_os.parent_process_id(state)
//   _runtime_os_page_size()                    stage1_xrt_os.page_size(state)
//   _runtime_os_user_cache_directory()         not modeled (no env/path derivation)
//   _runtime_os_user_config_directory()        not modeled (no env/path derivation)
//   _runtime_os_environ()                      stage1_xrt_os.environ(state)
//   _runtime_os_user_id()                      stage1_xrt_os.user_id(state)
//   _runtime_os_effective_user_id()            stage1_xrt_os.effective_user_id(state)
//   _runtime_os_group_id()                     stage1_xrt_os.group_id(state)
//   _runtime_os_effective_group_id()           stage1_xrt_os.effective_group_id(state)
//   _runtime_os_groups()                       stage1_xrt_os.groups(state)
//   _runtime_process_run(prog, args, in, cwd)  stage1_xrt_os.run(state, prog, args, in, cwd, behavior)
//   _runtime_process_shell(command)            stage1_xrt_os.shell(command) -> unsupported error
//   _runtime_process_spawn(prog, args, cwd)    stage1_xrt_os.spawn(state, spec) (flags 7)
//   _runtime_process_spawn_ex(prog, args, cwd, flags)
//                                              stage1_xrt_os.spawn_ex(state, spec, flags)
//   _runtime_process_id(handle)                stage1_xrt_os.process_pid(state, handle)
//   _runtime_process_read_stdout(handle, max)  stage1_xrt_os.read_stdout(state, handle, max)
//   _runtime_process_read_stderr(handle, max)  stage1_xrt_os.read_stderr(state, handle, max)
//   _runtime_process_write_stdin(handle, data) stage1_xrt_os.write_stdin(state, handle, data)
//   _runtime_process_close_stdin(handle)       stage1_xrt_os.close_stdin(state, handle)
//   _runtime_process_wait(handle)              stage1_xrt_os.wait(state, handle)
//   _runtime_process_try_wait(handle)          stage1_xrt_os.try_wait(state, handle)
//   _runtime_process_kill(handle)              stage1_xrt_os.kill(state, handle)
//   _runtime_process_kill_tree(handle)         stage1_xrt_os.kill_tree(state, handle)
//   _runtime_process_group_leader(handle)      stage1_xrt_os.group_leader(state, handle)
//   _runtime_process_signal_group(handle, sig) stage1_xrt_os.signal_group(state, handle, sig)
//   _runtime_process_setpgid(handle, pgid)     stage1_xrt_os.setpgid(state, handle, pgid)
//   _runtime_process_destroy(handle)           stage1_xrt_os.destroy(state, handle)
//
// Public API (qualified as stage1_xrt_os.<name>; declarations carry the
// `stage1_xrt_os_` prefix and can also be called by their full names):
//
//   Constants:
//     MAX_PROCESSES = 64                  // matches X_MAX_PROCESS_HANDLES
//     MAX_PROCESS_STREAM_BYTES = 16777216 // per-child stdin/stdout/stderr cap
//     MAX_READ_BYTES = 1073741824         // runtime process.read max_bytes cap
//     MAX_ARGUMENTS = 4096
//     MAX_ENVIRONMENT_ENTRIES = 4096
//     MAX_GROUPS = 4096
//     MAX_EXIT_CODE = 255
//     MAX_SIGNAL = 127
//     KILL_SIGNAL = 9
//     FLAG_STDIN = 1, FLAG_STDOUT = 2, FLAG_STDERR = 4, FLAG_NEW_GROUP = 8
//     ALL_FLAGS = 15, DEFAULT_SPAWN_FLAGS = 7
//     MAX_PAGE_SIZE = 1073741824, DEFAULT_PAGE_SIZE = 4096
//     DEFAULT_PROCESS_ID = 1000, DEFAULT_PARENT_PROCESS_ID = 999
//     DEFAULT_FIRST_CHILD_PID = 2000
//     DEFAULT_USER_ID = 1000, DEFAULT_GROUP_ID = 1000
//     READ_CHUNK_BYTES = 65536
//     INT64_MAX, INT64_MIN
//
//   Types:
//     choice Stage1XrtOsErrorKind { os_not_found, os_permission_denied,
//       os_already_exists, os_invalid_input, os_invalid_data,
//       os_out_of_range, os_unsupported, os_interrupted, os_would_block,
//       os_io_failure, os_invalid_state, os_other }
//     record Stage1XrtOsError { kind, status, message }
//     record Stage1XrtOsEnvEntry { name, value }
//     choice Stage1XrtOsProcessStatus {
//       status_running, status_exited(code: integer),
//       status_signaled(signal: integer) }
//     record Stage1XrtOsChildInput {
//       program, arguments, argv, environment, working_directory,
//       stdin_data: [integer], stdin_closed: boolean }
//     record Stage1XrtOsChildResult {
//       stdout_data: [integer], stderr_data: [integer],
//       exit_code: integer, exit_signal: integer }
//     record Stage1XrtOsSpawnSpec {
//       program, arguments, working_directory, environment,
//       env_clear, exit_after_polls,
//       behavior: function(Stage1XrtOsChildInput) -> Stage1XrtOsChildResult }
//     record Stage1XrtOsConfig {
//       program_name, arguments, environment, env_case_insensitive,
//       current_directory, home_directory, executable_path, hostname,
//       process_id, parent_process_id, page_size,
//       user_id, effective_user_id, group_id, effective_group_id, groups,
//       clock: Stage1XrtTimeClock }
//     record Stage1XrtOsState              // all OS config, env, counters, slots
//     record Stage1XrtOsWaitResult { finished, kind, code }
//     record Stage1XrtOsRunOutput { status, stdout_data: Bytes, stderr_data: Bytes }
//     record Stage1XrtOsProcessInfo        // diagnostic snapshot of one child
//     record Stage1XrtOsStats              // lifetime counters and slot totals
//     record Stage1XrtOsSnapshot           // copy of config/env + used process infos
//
//   State lifecycle and configuration:
//     new() -> Stage1XrtOsState
//       // defaults: program_name "xrt", no arguments/environment, case-
//       // sensitive environment, cwd "/", home "/home/xrt", executable
//       // "/usr/bin/xrt", hostname "xrt-host", pid 1000, ppid 999, page size
//       // 4096, uid/euid/gid/egid 1000, groups [1000], zero clock callbacks,
//       // no processes, next child pid 2000, all counters zero
//     default_config() -> Stage1XrtOsConfig
//     new_with_config(config) -> Result<Stage1XrtOsState, Stage1XrtOsError>
//       // validates every configured field; next_pid starts at max(2000,
//       // process_id + 1, parent_process_id + 1)
//     verify(state) -> Result<unit, Stage1XrtOsError>
//     stats(state) -> Stage1XrtOsStats
//     snapshot(state) -> Stage1XrtOsSnapshot
//     snapshot_text(state) -> string       // canonical length-prefixed text
//
//   OS configuration and queries:
//     program_name(state) -> string
//     arguments(state) -> [string]         // copy; empty strings allowed
//     set_program_name(mutable state, name) -> Result<unit, Stage1XrtOsError>
//     set_arguments(mutable state, arguments) -> Result<unit, Stage1XrtOsError>
//     environment(state, name) -> Option<string>
//     environment_contains(state, name) -> boolean
//     environment_entries(state) -> [Stage1XrtOsEnvEntry]   // copy
//     environ(state) -> [string]           // "NAME=VALUE" snapshot
//     set_environment(mutable state, name, value) -> Result<unit, Stage1XrtOsError>
//     remove_environment(mutable state, name) -> Result<unit, Stage1XrtOsError>
//     set_env_case_insensitive(mutable state, flag) -> Result<unit, Stage1XrtOsError>
//     current_directory(state) -> string
//     change_directory(mutable state, path) -> Result<unit, Stage1XrtOsError>
//     home_directory(state) -> Option<string>
//     set_home_directory(mutable state, path) -> Result<unit, Stage1XrtOsError>
//     executable_path(state) -> string
//     set_executable_path(mutable state, path) -> Result<unit, Stage1XrtOsError>
//     hostname(state) -> string
//     set_hostname(mutable state, name) -> Result<unit, Stage1XrtOsError>
//     process_id(state) -> integer
//     parent_process_id(state) -> integer
//     set_process_ids(mutable state, pid, ppid) -> Result<unit, Stage1XrtOsError>
//     page_size(state) -> integer
//     set_page_size(mutable state, size) -> Result<unit, Stage1XrtOsError>
//     user_id(state) / effective_user_id(state) / group_id(state) /
//     effective_group_id(state) -> integer
//     groups(state) -> [integer]           // copy
//     set_identity(mutable state, uid, euid, gid, egid, groups)
//       -> Result<unit, Stage1XrtOsError>
//     set_clock(mutable state, clock: Stage1XrtTimeClock)
//
//   Clock callbacks (caller-supplied via Stage1XrtTimeClock):
//     clock_monotonic_ns(mutable state) -> integer
//     clock_wall_ns(mutable state) -> integer
//     clock_sleep_ns(mutable state, ns) -> Result<unit, Stage1XrtOsError>
//       // validates ns >= 0; invokes clock.sleep_ns only when ns > 0
//
//   Process model:
//     spawn(mutable state, spec) -> Result<integer, Stage1XrtOsError>
//       // default flags 7 (stdin + stdout + stderr pipes)
//     spawn_ex(mutable state, spec, flags) -> Result<integer, Stage1XrtOsError>
//     process_pid(state, handle) -> Result<integer, Stage1XrtOsError>
//     read_stdout(mutable state, handle, max_bytes) -> Result<Bytes, Stage1XrtOsError>
//     read_stderr(mutable state, handle, max_bytes) -> Result<Bytes, Stage1XrtOsError>
//     write_stdin(mutable state, handle, data: Bytes) -> Result<integer, Stage1XrtOsError>
//     close_stdin(mutable state, handle) -> Result<unit, Stage1XrtOsError>
//     wait(mutable state, handle) -> Result<Stage1XrtOsWaitResult, Stage1XrtOsError>
//     try_wait(mutable state, handle) -> Result<Stage1XrtOsWaitResult, Stage1XrtOsError>
//     kill(mutable state, handle) -> Result<unit, Stage1XrtOsError>
//     kill_tree(mutable state, handle) -> Result<unit, Stage1XrtOsError>
//     signal_group(mutable state, handle, signal) -> Result<unit, Stage1XrtOsError>
//     group_leader(state, handle) -> Result<integer, Stage1XrtOsError>
//     setpgid(mutable state, handle, pgid) -> Result<unit, Stage1XrtOsError>
//     destroy(mutable state, handle) -> Result<unit, Stage1XrtOsError>
//     process_info(state, handle) -> Result<Stage1XrtOsProcessInfo, Stage1XrtOsError>
//     process_elapsed_ns(state, handle) -> Result<integer, Stage1XrtOsError>
//     run(mutable state, program, arguments, stdin: Bytes, working_directory,
//         behavior) -> Result<Stage1XrtOsRunOutput, Stage1XrtOsError>
//     shell(command) -> Result<integer, Stage1XrtOsError>  // always unsupported
//     scripted_spec(program, arguments, stdout_data, stderr_data,
//                   exit_code, exit_signal, exit_after_polls) -> Stage1XrtOsSpawnSpec
//     echo_spec(program, arguments, exit_after_polls) -> Stage1XrtOsSpawnSpec
//
// Environment table semantics (case sensitivity):
//   - Entries are stored in insertion order; `environ` and
//     `environment_entries` preserve that order, which is deterministic and
//     independent of host environment-block order.  There are no duplicate
//     names under the active comparison mode.
//   - Default mode is case-sensitive (byte/string equality).  Setting
//     `env_case_insensitive = true` (via config or set_env_case_insensitive)
//     compares names by ASCII case folding only: scalar codes 'A'..'Z'
//     (65..90) fold to 'a'..'z'; all other scalar values compare exactly.
//     Unicode case folding is NOT performed.  Enabling the mode when two
//     existing entries differ only by ASCII case returns os_invalid_state.
//   - Valid variable names are non-empty, contain no '=' (61), and contain no
//     NUL (0).  Values may be empty and may contain '=' but not NUL.
//     `environment` treats an invalid name as absent (Option.none), matching
//     the runtime's getenv miss.  `set_environment` and `remove_environment`
//     reject invalid names with os_invalid_input (runtime status 4).
//   - set_environment replaces an existing entry's value and keeps the
//     stored name's original spelling; otherwise it appends.  In
//     case-insensitive mode it replaces the first case-folded match.
//     remove_environment removes every matching entry (at most one under the
//     invariant) and succeeds when the name is absent, matching unsetenv /
//     SetEnvironmentVariable(name, NULL).  environ renders "NAME=VALUE".
//   - The model environment is independent of the host environment and of
//     home_directory (home is configured directly, not derived from HOME).
//
// Process model semantics:
//   - Handles are 1-based indices into a 64-slot table (MAX_PROCESSES).  Spawn
//     picks the first unused slot; destroy resets that slot to an unused
//     tombstone so a later spawn can reuse the handle (matching the runtime's
//     used-flag slot allocation).  PIDs come from a monotonic counter
//     (next_pid, default 2000) and are never reused; allocation skips the
//     configured current process_id and parent_process_id and any PID already
//     in use.  Exhaustion at INT64_MAX returns os_out_of_range without
//     consuming a slot or PID.  A spawn failure increments spawn_failures.
//   - spawn uses flags 7 (stdin/stdout/stderr pipes).  spawn_ex validates
//     flags in 0..15: bit 0 (1) creates the stdin pipe, bit 1 (2) the stdout
//     pipe, bit 2 (4) the stderr pipe, bit 3 (8) starts the child in its own
//     process group (pgid = pid).  The runtime masks flags with & 15; this
//     model rejects out-of-range flags as os_invalid_input.  Without a pipe
//     flag the corresponding stream is absent: write_stdin errors
//     "stdin is closed"; read_stdout/read_stderr return empty; child
//     behavior stdout/stderr bytes are discarded (modeled as going to the
//     uncaptured parent console).
//   - Spawn snapshots program, arguments (argv = [program] + arguments),
//     working directory ("" inherits state.current_directory verbatim; no
//     normalization or existence check), and the child environment.  The
//     child environment starts from the parent's environment snapshot unless
//     env_clear is true, then spec.environment overrides are applied in order
//     (replacing an existing name under the active case mode, keeping its
//     stored spelling, or appending).  Later parent environment changes do
//     not affect an already spawned child.
//   - Execution is lazy and logical, not wall-clock: spawn does not run the
//     child.  The child behavior callback runs exactly once when `wait` is
//     called on a running child, or when `try_wait` has performed
//     exit_after_polls unsuccessful polls (exit_after_polls = 0 means the
//     first try_wait completes it; k > 0 means k try_wait calls return
//     finished = false and the next call completes it).  wait completes
//     immediately regardless of polls_remaining.  There are no background
//     threads and no time-based transitions; the model never sleeps.
//   - The behavior receives copies of the captured program, arguments, argv,
//     child environment, working directory, stdin byte buffer, and
//     stdin_closed (true when the stdin pipe is absent or close_stdin was
//     called).  It returns stdout_data/stderr_data byte lists plus exit_code
//     and exit_signal.  Byte values are masked to 0..255 on storage.  exit_code
//     must be 0..255; exit_signal must be 0..127; 0 means a normal exit and
//     >0 means signaled.  Invalid results return os_invalid_data (or
//     os_out_of_range for output larger than MAX_PROCESS_STREAM_BYTES) and
//     leave the child running so the caller may retry or destroy it.  A
//     behavior should be deterministic and pure; the model invokes it once on
//     success (child_runs counter).
//   - Completion records clock.monotonic_ns() into ended_at_ns; spawn records
//     it into started_at_ns.  process_elapsed_ns returns the checked
//     difference for a finished child and errors while running or on int64
//     overflow.  Reads of the clock increment clock_reads; positive sleeps
//     increment sleeps.  The default clock returns 0 for every callback and
//     does nothing on sleep.
//   - stdin: write_stdin requires an open stdin pipe and a running child;
//     after completion/kill it returns os_io_failure "child stdin is closed"
//     (runtime EPIPE status 10).  Writes append to a bounded buffer
//     (MAX_PROCESS_STREAM_BYTES).  close_stdin is idempotent and succeeds
//     after completion too.  Completion does not itself close stdin_open
//     (mirroring a parent-owned pipe handle); writes are rejected because the
//     child is no longer running.
//   - stdout/stderr: captured only when the pipe flag is set.  Reads never
//     block: while the child is running a read returns empty Bytes and leaves
//     the pipe open; once finished, a read returns up to max_bytes from the
//     cursor and closes the pipe as soon as the cursor reaches the end of
//     captured data (subsequent reads return empty Bytes, matching the
//     runtime's empty-bytes result for a closed pipe).  max_bytes must be
//     1..MAX_READ_BYTES and is validated before the handle (runtime panic
//     order).  A read on a closed or absent pipe returns empty Bytes.
//   - wait returns finished = true with kind 0/code exit code for exited, or
//     kind 1/code signal for signaled.  try_wait returns finished = false,
//     kind 0, code 0 while running.  Both are idempotent after completion.
//   - kill sends KILL_SIGNAL (9) to a running child, closing stdout/stderr
//     without running the child behavior; already finished children are a
//     no-op.  kill_tree behaves like kill on the child's process group when
//     pgid > 0 (all running modeled children with that pgid), otherwise on
//     the child itself; an already finished handle is a no-op.  signal_group
//     validates signal 0..127; signal 0 is a no-op probe, any non-zero signal
//     terminates every targeted running child as status_signaled(signal) (no
//     handlers are modeled).  setpgid(handle, 0) sets pgid = pid; a positive
//     pgid joins that group without requiring it to exist yet; negative pgid
//     is os_invalid_input and a finished
//     child returns os_invalid_state.  group_leader returns the stored pgid
//     (0 when none).  destroy releases the slot without killing the child;
//     all later handle operations return "invalid process handle".
//   - run is the process.run convenience: spawn with flags 7, optional
//     write_stdin (skipped for empty input), close_stdin, wait, drain
//     stdout/stderr in READ_CHUNK_BYTES chunks, destroy, and return the
//     status plus captured Bytes.  It validates stdin size before spawning.
//   - shell always returns os_unsupported: no shell interpreter is modeled.
//
// Simulation limits (honest):
//   - No real OS calls, filesystem, path normalization/existence checks,
//     symlinks, environment inheritance, host clock, locale, timezone, users,
//     permissions, or process execution.  Configured identity/path/hostname/
//     page-size values are model inputs, not host facts.
//   - No concurrency, signals delivered asynchronously, signal handlers,
//     process trees beyond modeled process groups, PTYs, job objects,
//     threads, dynamic loading (os.dlopen/dlsym/dlclose), resource usage, or
//     exit-status truncation beyond the documented 0..255 / 0..127 ranges.
//   - os.platform_info, os.exit, os.user_cache_directory, and
//     os.user_config_directory have no model counterpart; home_directory is
//     not derived from environment variables.
//   - Reads never block and there is no would_block path; the model returns
//     empty while running.  wait never sleeps.  A child's output exists only
//     after its behavior runs at completion; partial output before kill is
//     not modeled.
//   - Environment ordering is insertion order, not host order.  Case folding
//     is ASCII-only.  Stream and table caps (64 processes, 4096 args/env/groups,
//     16 MiB streams, 1 GiB read request) are deterministic model bounds, not
//     host limits.
//   - Snapshot/snapshot_text cover OS configuration, environment, and used
//     child slots; they do not include the clock callbacks or child behavior
//     closures (and therefore cannot detect differences in callback identity
//     beyond observable effects).
//
// Snapshot text encoding (for determinism comparisons, not a parser):
//   Length-prefixed strings are written as "<scalar-length>:<text>;", integers
//   as "<decimal>;", and booleans as "0;" / "1;".  The text starts with
//   "xrt_os(" and ends with ")", with fields in declaration order.

module stage1_xrt_os

import bytes
import stage1_xrt
import stage1_xrt_time

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_OS_MAX_PROCESSES = 64
constant STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES = 16777216
constant STAGE1_XRT_OS_MAX_READ_BYTES = 1073741824
constant STAGE1_XRT_OS_MAX_ARGUMENTS = 4096
constant STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES = 4096
constant STAGE1_XRT_OS_MAX_GROUPS = 4096
constant STAGE1_XRT_OS_MAX_EXIT_CODE = 255
constant STAGE1_XRT_OS_MAX_SIGNAL = 127
constant STAGE1_XRT_OS_KILL_SIGNAL = 9
constant STAGE1_XRT_OS_FLAG_STDIN = 1
constant STAGE1_XRT_OS_FLAG_STDOUT = 2
constant STAGE1_XRT_OS_FLAG_STDERR = 4
constant STAGE1_XRT_OS_FLAG_NEW_GROUP = 8
constant STAGE1_XRT_OS_ALL_FLAGS = 15
constant STAGE1_XRT_OS_DEFAULT_SPAWN_FLAGS = 7
constant STAGE1_XRT_OS_MAX_PAGE_SIZE = 1073741824
constant STAGE1_XRT_OS_DEFAULT_PAGE_SIZE = 4096
constant STAGE1_XRT_OS_DEFAULT_PROCESS_ID = 1000
constant STAGE1_XRT_OS_DEFAULT_PARENT_PROCESS_ID = 999
constant STAGE1_XRT_OS_DEFAULT_FIRST_CHILD_PID = 2000
constant STAGE1_XRT_OS_DEFAULT_USER_ID = 1000
constant STAGE1_XRT_OS_DEFAULT_GROUP_ID = 1000
constant STAGE1_XRT_OS_READ_CHUNK_BYTES = 65536
constant STAGE1_XRT_OS_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_OS_INT64_MIN = -9223372036854775807 - 1

// ---------------------------------------------------------------- types

choice Stage1XrtOsErrorKind {
    os_not_found,
    os_permission_denied,
    os_already_exists,
    os_invalid_input,
    os_invalid_data,
    os_out_of_range,
    os_unsupported,
    os_interrupted,
    os_would_block,
    os_io_failure,
    os_invalid_state,
    os_other,
}

record Stage1XrtOsError {
    kind: Stage1XrtOsErrorKind,
    status: integer,
    message: string,
}

record Stage1XrtOsEnvEntry {
    name: string,
    value: string,
}

choice Stage1XrtOsProcessStatus {
    status_running,
    status_exited(code: integer),
    status_signaled(signal: integer),
}

record Stage1XrtOsChildInput {
    program: string,
    arguments: [string],
    argv: [string],
    environment: [Stage1XrtOsEnvEntry],
    working_directory: string,
    stdin_data: [integer],
    stdin_closed: boolean,
}

record Stage1XrtOsChildResult {
    stdout_data: [integer],
    stderr_data: [integer],
    exit_code: integer,
    exit_signal: integer,
}

record Stage1XrtOsSpawnSpec {
    program: string,
    arguments: [string],
    working_directory: string,
    environment: [Stage1XrtOsEnvEntry],
    env_clear: boolean,
    exit_after_polls: integer,
    behavior: function(Stage1XrtOsChildInput) -> Stage1XrtOsChildResult,
}

record Stage1XrtOsConfig {
    program_name: string,
    arguments: [string],
    environment: [Stage1XrtOsEnvEntry],
    env_case_insensitive: boolean,
    current_directory: string,
    home_directory: string,
    executable_path: string,
    hostname: string,
    process_id: integer,
    parent_process_id: integer,
    page_size: integer,
    user_id: integer,
    effective_user_id: integer,
    group_id: integer,
    effective_group_id: integer,
    groups: [integer],
    clock: Stage1XrtTimeClock,
}

record Stage1XrtOsProcess {
    handle: integer,
    used: boolean,
    pid: integer,
    program: string,
    arguments: [string],
    argv: [string],
    working_directory: string,
    environment: [Stage1XrtOsEnvEntry],
    flags: integer,
    pgid: integer,
    status: Stage1XrtOsProcessStatus,
    exit_kind: integer,
    exit_code: integer,
    stdin_open: boolean,
    stdout_open: boolean,
    stderr_open: boolean,
    stdin_data: [integer],
    stdout_data: [integer],
    stderr_data: [integer],
    stdout_cursor: integer,
    stderr_cursor: integer,
    polls_remaining: integer,
    behavior: function(Stage1XrtOsChildInput) -> Stage1XrtOsChildResult,
    started_at_ns: integer,
    ended_at_ns: integer,
    stdin_writes: integer,
    stdout_reads: integer,
    stderr_reads: integer,
}

record Stage1XrtOsState {
    program_name: string,
    arguments: [string],
    environment: [Stage1XrtOsEnvEntry],
    env_case_insensitive: boolean,
    current_directory: string,
    home_directory: string,
    executable_path: string,
    hostname: string,
    process_id: integer,
    parent_process_id: integer,
    page_size: integer,
    user_id: integer,
    effective_user_id: integer,
    group_id: integer,
    effective_group_id: integer,
    groups: [integer],
    clock: Stage1XrtTimeClock,
    processes: [Stage1XrtOsProcess],
    next_pid: integer,
    environment_sets: integer,
    environment_removes: integer,
    directory_changes: integer,
    spawns: integer,
    spawn_failures: integer,
    child_runs: integer,
    waits: integer,
    try_waits: integer,
    kills: integer,
    kill_trees: integer,
    signal_groups: integer,
    group_changes: integer,
    destroys: integer,
    stdin_writes: integer,
    stdout_reads: integer,
    stderr_reads: integer,
    stdin_bytes_written: integer,
    stdout_bytes_captured: integer,
    stderr_bytes_captured: integer,
    clock_reads: integer,
    sleeps: integer,
}

record Stage1XrtOsWaitResult {
    finished: boolean,
    kind: integer,
    code: integer,
}

record Stage1XrtOsRunOutput {
    status: Stage1XrtOsProcessStatus,
    stdout_data: Bytes,
    stderr_data: Bytes,
}

record Stage1XrtOsProcessInfo {
    handle: integer,
    pid: integer,
    program: string,
    arguments: [string],
    argv: [string],
    working_directory: string,
    environment: [Stage1XrtOsEnvEntry],
    flags: integer,
    pgid: integer,
    status: Stage1XrtOsProcessStatus,
    exit_kind: integer,
    exit_code: integer,
    stdin_open: boolean,
    stdout_open: boolean,
    stderr_open: boolean,
    stdin_bytes: integer,
    stdout_bytes: integer,
    stderr_bytes: integer,
    stdout_cursor: integer,
    stderr_cursor: integer,
    polls_remaining: integer,
    started_at_ns: integer,
    ended_at_ns: integer,
    stdin_writes: integer,
    stdout_reads: integer,
    stderr_reads: integer,
}

record Stage1XrtOsStats {
    environment_entries: integer,
    environment_sets: integer,
    environment_removes: integer,
    directory_changes: integer,
    process_slots: integer,
    processes_used: integer,
    processes_running: integer,
    processes_exited: integer,
    processes_signaled: integer,
    spawns: integer,
    spawn_failures: integer,
    child_runs: integer,
    waits: integer,
    try_waits: integer,
    kills: integer,
    kill_trees: integer,
    signal_groups: integer,
    group_changes: integer,
    destroys: integer,
    stdin_writes: integer,
    stdout_reads: integer,
    stderr_reads: integer,
    stdin_bytes_written: integer,
    stdout_bytes_captured: integer,
    stderr_bytes_captured: integer,
    clock_reads: integer,
    sleeps: integer,
    next_pid: integer,
}

record Stage1XrtOsSnapshot {
    program_name: string,
    arguments: [string],
    environment: [Stage1XrtOsEnvEntry],
    env_case_insensitive: boolean,
    current_directory: string,
    home_directory: string,
    executable_path: string,
    hostname: string,
    process_id: integer,
    parent_process_id: integer,
    page_size: integer,
    user_id: integer,
    effective_user_id: integer,
    group_id: integer,
    effective_group_id: integer,
    groups: [integer],
    next_pid: integer,
    processes: [Stage1XrtOsProcessInfo],
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_os_internal_status(kind: Stage1XrtOsErrorKind) -> integer {
    when kind is {
        Stage1XrtOsErrorKind.os_not_found => { return 1 }
        Stage1XrtOsErrorKind.os_permission_denied => { return 2 }
        Stage1XrtOsErrorKind.os_already_exists => { return 3 }
        Stage1XrtOsErrorKind.os_invalid_input => { return 4 }
        Stage1XrtOsErrorKind.os_invalid_data => { return 5 }
        Stage1XrtOsErrorKind.os_out_of_range => { return 6 }
        Stage1XrtOsErrorKind.os_unsupported => { return 7 }
        Stage1XrtOsErrorKind.os_interrupted => { return 8 }
        Stage1XrtOsErrorKind.os_would_block => { return 9 }
        Stage1XrtOsErrorKind.os_io_failure => { return 10 }
        Stage1XrtOsErrorKind.os_invalid_state => { return 11 }
        Stage1XrtOsErrorKind.os_other => { return 12 }
    }
    return 12
}

function stage1_xrt_os_internal_error(kind: Stage1XrtOsErrorKind, message: string) -> Stage1XrtOsError {
    return Stage1XrtOsError(
        kind: kind,
        status: stage1_xrt_os_internal_status(kind),
        message: "stage1_xrt_os: " + message)
}

function stage1_xrt_os_internal_err_input(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_invalid_input, message)
}

function stage1_xrt_os_internal_err_data(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_invalid_data, message)
}

function stage1_xrt_os_internal_err_range(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_out_of_range, message)
}

function stage1_xrt_os_internal_err_unsupported(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_unsupported, message)
}

function stage1_xrt_os_internal_err_io(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_io_failure, message)
}

function stage1_xrt_os_internal_err_state(message: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_invalid_state, message)
}

function stage1_xrt_os_internal_err_verify(detail: string) -> Stage1XrtOsError {
    return stage1_xrt_os_internal_error(Stage1XrtOsErrorKind.os_invalid_state, "verify: " + detail)
}

function stage1_xrt_os_internal_has_nul(text: string) -> boolean {
    let count = text.length()
    let mutable index = 0
    while index < count {
        if (text[index] as integer) == 0 then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_os_internal_has_equals(text: string) -> boolean {
    let count = text.length()
    let mutable index = 0
    while index < count {
        if (text[index] as integer) == 61 then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_os_internal_valid_env_name(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    if stage1_xrt_os_internal_has_equals(name) then {
        return false
    }
    if stage1_xrt_os_internal_has_nul(name) then {
        return false
    }
    return true
}

function stage1_xrt_os_internal_valid_env_value(value: string) -> boolean {
    return not stage1_xrt_os_internal_has_nul(value)
}

// ASCII-only fold of one scalar code point ('A'..'Z' -> 'a'..'z').
function stage1_xrt_os_internal_fold_code(code: integer) -> integer {
    if code >= 65 and code <= 90 then {
        return code + 32
    }
    return code
}

function stage1_xrt_os_internal_fold_equal(a: string, b: string) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable index = 0
    while index < a.length() {
        if stage1_xrt_os_internal_fold_code(a[index] as integer) != stage1_xrt_os_internal_fold_code(b[index] as integer) then {
            return false
        }
        index += 1
    }
    return true
}

function stage1_xrt_os_internal_copy_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable index = 0
    while index < items.length() {
        out.push(items[index])
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_copy_ints(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < items.length() {
        out.push(items[index])
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_copy_entries(items: [Stage1XrtOsEnvEntry]) -> [Stage1XrtOsEnvEntry] {
    let mutable out: [Stage1XrtOsEnvEntry] = []
    let mutable index = 0
    while index < items.length() {
        let entry = items[index]
        out.push(Stage1XrtOsEnvEntry(name: entry.name, value: entry.value))
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_bytes_to_list(data: Bytes) -> [integer] {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(stage1_xrt.byte_at(data, index) & 255)
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_list_to_bytes(values: [integer]) -> Bytes {
    let count = values.length()
    let out = bytes.new(count)
    let mutable index = 0
    while index < count {
        bytes.append(out, values[index] & 255)
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_masked_list(values: [integer]) -> [integer] {
    let count = values.length()
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(values[index] & 255)
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_saturating_inc(value: integer) -> integer {
    if value < STAGE1_XRT_OS_INT64_MAX then {
        return value + 1
    }
    return value
}

function stage1_xrt_os_internal_saturating_add(a: integer, b: integer) -> integer {
    if b <= 0 then {
        return a
    }
    if a > STAGE1_XRT_OS_INT64_MAX - b then {
        return STAGE1_XRT_OS_INT64_MAX
    }
    return a + b
}

function stage1_xrt_os_internal_checked_sub(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a < STAGE1_XRT_OS_INT64_MIN + b then {
        return Option.none
    }
    if b < 0 and a > STAGE1_XRT_OS_INT64_MAX + b then {
        return Option.none
    }
    return Option.some(value: a - b)
}

function stage1_xrt_os_internal_valid_page_size(size: integer) -> boolean {
    if size <= 0 then {
        return false
    }
    if size > STAGE1_XRT_OS_MAX_PAGE_SIZE then {
        return false
    }
    return (size & (size - 1)) == 0
}

function stage1_xrt_os_internal_valid_bytes(values: [integer]) -> boolean {
    let mutable index = 0
    while index < values.length() {
        if values[index] < 0 or values[index] > 255 then {
            return false
        }
        index += 1
    }
    return true
}

function stage1_xrt_os_internal_status_running(status: Stage1XrtOsProcessStatus) -> boolean {
    when status is {
        Stage1XrtOsProcessStatus.status_running => { return true }
        Stage1XrtOsProcessStatus.status_exited(code: _) => { return false }
        Stage1XrtOsProcessStatus.status_signaled(signal: _) => { return false }
    }
    return false
}

function stage1_xrt_os_internal_default_clock() -> Stage1XrtTimeClock {
    return Stage1XrtTimeClock(
        wall_ns: function() -> integer { return 0 },
        monotonic_ns: function() -> integer { return 0 },
        sleep_ns: function(ns: integer) -> unit { },
        local_offset_seconds: function(seconds: integer) -> integer { return 0 })
}

function stage1_xrt_os_internal_read_monotonic(mutable state: Stage1XrtOsState) -> integer {
    let read = state.clock.monotonic_ns
    let value = read()
    state.clock_reads = stage1_xrt_os_internal_saturating_inc(state.clock_reads)
    return value
}

function stage1_xrt_os_internal_read_wall(mutable state: Stage1XrtOsState) -> integer {
    let read = state.clock.wall_ns
    let value = read()
    state.clock_reads = stage1_xrt_os_internal_saturating_inc(state.clock_reads)
    return value
}

function stage1_xrt_os_internal_env_find(entries: [Stage1XrtOsEnvEntry], name: string, case_insensitive: boolean) -> integer {
    let mutable index = 0
    while index < entries.length() {
        let entry_name = entries[index].name
        let mutable matched = false
        if case_insensitive then {
            matched = stage1_xrt_os_internal_fold_equal(entry_name, name)
        } else {
            matched = entry_name == name
        }
        if matched then {
            return index
        }
        index += 1
    }
    return -1
}

function stage1_xrt_os_internal_env_duplicate(entries: [Stage1XrtOsEnvEntry], case_insensitive: boolean) -> boolean {
    let mutable i = 0
    while i < entries.length() {
        let mutable j = i + 1
        while j < entries.length() {
            let mutable same = false
            if case_insensitive then {
                same = stage1_xrt_os_internal_fold_equal(entries[i].name, entries[j].name)
            } else {
                same = entries[i].name == entries[j].name
            }
            if same then {
                return true
            }
            j += 1
        }
        i += 1
    }
    return false
}

function stage1_xrt_os_internal_env_without(entries: [Stage1XrtOsEnvEntry], name: string, case_insensitive: boolean) -> [Stage1XrtOsEnvEntry] {
    let mutable out: [Stage1XrtOsEnvEntry] = []
    let mutable index = 0
    while index < entries.length() {
        let entry = entries[index]
        let mutable same = false
        if case_insensitive then {
            same = stage1_xrt_os_internal_fold_equal(entry.name, name)
        } else {
            same = entry.name == name
        }
        if not same then {
            out.push(Stage1XrtOsEnvEntry(name: entry.name, value: entry.value))
        }
        index += 1
    }
    return out
}

function stage1_xrt_os_internal_tombstone(handle: integer) -> Stage1XrtOsProcess {
    return Stage1XrtOsProcess(
        handle: handle,
        used: false,
        pid: 0,
        program: "",
        arguments: [],
        argv: [],
        working_directory: "",
        environment: [],
        flags: 0,
        pgid: 0,
        status: Stage1XrtOsProcessStatus.status_running,
        exit_kind: 0,
        exit_code: 0,
        stdin_open: false,
        stdout_open: false,
        stderr_open: false,
        stdin_data: [],
        stdout_data: [],
        stderr_data: [],
        stdout_cursor: 0,
        stderr_cursor: 0,
        polls_remaining: 0,
        behavior: function(input: Stage1XrtOsChildInput) -> Stage1XrtOsChildResult {
            return Stage1XrtOsChildResult(
                stdout_data: [], stderr_data: [], exit_code: 0, exit_signal: 0)
        },
        started_at_ns: 0,
        ended_at_ns: 0,
        stdin_writes: 0,
        stdout_reads: 0,
        stderr_reads: 0)
}

function stage1_xrt_os_internal_require_handle(state: Stage1XrtOsState, handle: integer, operation: string) -> Result<integer, Stage1XrtOsError> {
    if handle < 1 or handle > state.processes.length() then {
        return Result.error(problem: stage1_xrt_os_internal_err_state(
            operation + ": invalid process handle"))
    }
    let index = handle - 1
    if not state.processes[index].used then {
        return Result.error(problem: stage1_xrt_os_internal_err_state(
            operation + ": invalid process handle"))
    }
    return Result.ok(value: index)
}

function stage1_xrt_os_internal_alloc_pid(mutable state: Stage1XrtOsState) -> Result<integer, Stage1XrtOsError> {
    let mutable candidate = state.next_pid
    if candidate < 1 then {
        return Result.error(problem: stage1_xrt_os_internal_err_state(
            "process.spawn: process id counter is invalid"))
    }
    while candidate < STAGE1_XRT_OS_INT64_MAX {
        let mutable reserved = false
        if candidate == state.process_id or candidate == state.parent_process_id then {
            reserved = true
        } else {
            let mutable index = 0
            while index < state.processes.length() {
                if state.processes[index].used and state.processes[index].pid == candidate then {
                    reserved = true
                }
                index += 1
            }
        }
        if not reserved then {
            return Result.ok(value: candidate)
        }
        candidate += 1
    }
    return Result.error(problem: stage1_xrt_os_internal_err_range(
        "process.spawn: process id space exhausted"))
}

function stage1_xrt_os_internal_resolve_environment(state: Stage1XrtOsState, overrides: [Stage1XrtOsEnvEntry], env_clear: boolean) -> Result<[Stage1XrtOsEnvEntry], Stage1XrtOsError> {
    if overrides.length() > STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.spawn: too many environment entries"))
    }
    let mutable index = 0
    while index < overrides.length() {
        let entry = overrides[index]
        if not stage1_xrt_os_internal_valid_env_name(entry.name) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "process.spawn: invalid environment variable name"))
        }
        if not stage1_xrt_os_internal_valid_env_value(entry.value) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "process.spawn: invalid environment variable value"))
        }
        index += 1
    }
    let mutable resolved: [Stage1XrtOsEnvEntry] = []
    if not env_clear then {
        resolved = stage1_xrt_os_internal_copy_entries(state.environment)
    }
    index = 0
    while index < overrides.length() {
        let entry = overrides[index]
        let found = stage1_xrt_os_internal_env_find(
            resolved, entry.name, state.env_case_insensitive)
        if found >= 0 then {
            let existing = resolved[found]
            resolved[found] = Stage1XrtOsEnvEntry(name: existing.name, value: entry.value)
        } else {
            if resolved.length() >= STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
                return Result.error(problem: stage1_xrt_os_internal_err_range(
                    "process.spawn: too many environment entries"))
            }
            resolved.push(Stage1XrtOsEnvEntry(name: entry.name, value: entry.value))
        }
        index += 1
    }
    return Result.ok(value: resolved)
}

function stage1_xrt_os_internal_complete_process(mutable state: Stage1XrtOsState, index: integer) -> Result<unit, Stage1XrtOsError> {
    let proc = state.processes[index]
    let input = Stage1XrtOsChildInput(
        program: proc.program,
        arguments: stage1_xrt_os_internal_copy_strings(proc.arguments),
        argv: stage1_xrt_os_internal_copy_strings(proc.argv),
        environment: stage1_xrt_os_internal_copy_entries(proc.environment),
        working_directory: proc.working_directory,
        stdin_data: stage1_xrt_os_internal_copy_ints(proc.stdin_data),
        stdin_closed: not proc.stdin_open)
    let run_behavior = proc.behavior
    let result = run_behavior(input)
    if result.exit_signal < 0 or result.exit_signal > STAGE1_XRT_OS_MAX_SIGNAL then {
        return Result.error(problem: stage1_xrt_os_internal_err_data(
            "process.spawn: child behavior returned invalid exit signal "
                + string(result.exit_signal)))
    }
    if result.exit_code < 0 or result.exit_code > STAGE1_XRT_OS_MAX_EXIT_CODE then {
        return Result.error(problem: stage1_xrt_os_internal_err_data(
            "process.spawn: child behavior returned invalid exit code "
                + string(result.exit_code)))
    }
    if result.stdout_data.length() > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.spawn: child stdout exceeds maximum stream size"))
    }
    if result.stderr_data.length() > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.spawn: child stderr exceeds maximum stream size"))
    }
    let mutable captured_out: [integer] = []
    if (proc.flags & STAGE1_XRT_OS_FLAG_STDOUT) != 0 then {
        captured_out = stage1_xrt_os_internal_masked_list(result.stdout_data)
    }
    let mutable captured_err: [integer] = []
    if (proc.flags & STAGE1_XRT_OS_FLAG_STDERR) != 0 then {
        captured_err = stage1_xrt_os_internal_masked_list(result.stderr_data)
    }
    let ended = stage1_xrt_os_internal_read_monotonic(state)
    let mutable updated = proc
    if result.exit_signal > 0 then {
        updated.status = Stage1XrtOsProcessStatus.status_signaled(signal: result.exit_signal)
        updated.exit_kind = 1
        updated.exit_code = result.exit_signal
    } else {
        updated.status = Stage1XrtOsProcessStatus.status_exited(code: result.exit_code)
        updated.exit_kind = 0
        updated.exit_code = result.exit_code
    }
    updated.stdout_data = captured_out
    updated.stderr_data = captured_err
    updated.stdout_cursor = 0
    updated.stderr_cursor = 0
    let mutable out_open = false
    if (proc.flags & STAGE1_XRT_OS_FLAG_STDOUT) != 0 and captured_out.length() > 0 then {
        out_open = true
    }
    updated.stdout_open = out_open
    let mutable err_open = false
    if (proc.flags & STAGE1_XRT_OS_FLAG_STDERR) != 0 and captured_err.length() > 0 then {
        err_open = true
    }
    updated.stderr_open = err_open
    updated.polls_remaining = 0
    updated.ended_at_ns = ended
    state.processes[index] = updated
    state.child_runs = stage1_xrt_os_internal_saturating_inc(state.child_runs)
    state.stdout_bytes_captured = stage1_xrt_os_internal_saturating_add(
        state.stdout_bytes_captured, captured_out.length())
    state.stderr_bytes_captured = stage1_xrt_os_internal_saturating_add(
        state.stderr_bytes_captured, captured_err.length())
    return Result.ok(value: ())
}

function stage1_xrt_os_internal_finish_signal(mutable state: Stage1XrtOsState, index: integer, signal: integer) {
    let mutable proc = state.processes[index]
    proc.status = Stage1XrtOsProcessStatus.status_signaled(signal: signal)
    proc.exit_kind = 1
    proc.exit_code = signal
    proc.ended_at_ns = stage1_xrt_os_internal_read_monotonic(state)
    proc.polls_remaining = 0
    proc.stdout_open = false
    proc.stderr_open = false
    proc.stdout_data = []
    proc.stderr_data = []
    proc.stdout_cursor = 0
    proc.stderr_cursor = 0
    state.processes[index] = proc
}

function stage1_xrt_os_internal_signal_target(mutable state: Stage1XrtOsState, index: integer, signal: integer) {
    let proc = state.processes[index]
    if proc.pgid > 0 then {
        let target = proc.pgid
        let mutable i = 0
        while i < state.processes.length() {
            if state.processes[i].used and state.processes[i].pgid == target and stage1_xrt_os_internal_status_running(state.processes[i].status) then {
                stage1_xrt_os_internal_finish_signal(state, i, signal)
            }
            i += 1
        }
    } else {
        stage1_xrt_os_internal_finish_signal(state, index, signal)
    }
}

function stage1_xrt_os_internal_state_from_config(config: Stage1XrtOsConfig) -> Stage1XrtOsState {
    let mutable next_pid = STAGE1_XRT_OS_DEFAULT_FIRST_CHILD_PID
    let after_pid = stage1_xrt_os_internal_saturating_inc(config.process_id)
    if after_pid > next_pid then {
        next_pid = after_pid
    }
    let after_ppid = stage1_xrt_os_internal_saturating_inc(config.parent_process_id)
    if after_ppid > next_pid then {
        next_pid = after_ppid
    }
    return Stage1XrtOsState(
        program_name: config.program_name,
        arguments: stage1_xrt_os_internal_copy_strings(config.arguments),
        environment: stage1_xrt_os_internal_copy_entries(config.environment),
        env_case_insensitive: config.env_case_insensitive,
        current_directory: config.current_directory,
        home_directory: config.home_directory,
        executable_path: config.executable_path,
        hostname: config.hostname,
        process_id: config.process_id,
        parent_process_id: config.parent_process_id,
        page_size: config.page_size,
        user_id: config.user_id,
        effective_user_id: config.effective_user_id,
        group_id: config.group_id,
        effective_group_id: config.effective_group_id,
        groups: stage1_xrt_os_internal_copy_ints(config.groups),
        clock: config.clock,
        processes: [],
        next_pid: next_pid,
        environment_sets: 0,
        environment_removes: 0,
        directory_changes: 0,
        spawns: 0,
        spawn_failures: 0,
        child_runs: 0,
        waits: 0,
        try_waits: 0,
        kills: 0,
        kill_trees: 0,
        signal_groups: 0,
        group_changes: 0,
        destroys: 0,
        stdin_writes: 0,
        stdout_reads: 0,
        stderr_reads: 0,
        stdin_bytes_written: 0,
        stdout_bytes_captured: 0,
        stderr_bytes_captured: 0,
        clock_reads: 0,
        sleeps: 0)
}

// ---------------------------------------------------------------- configuration lifecycle

function stage1_xrt_os_default_config() -> Stage1XrtOsConfig {
    return Stage1XrtOsConfig(
        program_name: "xrt",
        arguments: [],
        environment: [],
        env_case_insensitive: false,
        current_directory: "/",
        home_directory: "/home/xrt",
        executable_path: "/usr/bin/xrt",
        hostname: "xrt-host",
        process_id: STAGE1_XRT_OS_DEFAULT_PROCESS_ID,
        parent_process_id: STAGE1_XRT_OS_DEFAULT_PARENT_PROCESS_ID,
        page_size: STAGE1_XRT_OS_DEFAULT_PAGE_SIZE,
        user_id: STAGE1_XRT_OS_DEFAULT_USER_ID,
        effective_user_id: STAGE1_XRT_OS_DEFAULT_USER_ID,
        group_id: STAGE1_XRT_OS_DEFAULT_GROUP_ID,
        effective_group_id: STAGE1_XRT_OS_DEFAULT_GROUP_ID,
        groups: [STAGE1_XRT_OS_DEFAULT_GROUP_ID],
        clock: stage1_xrt_os_internal_default_clock())
}

function stage1_xrt_os_new() -> Stage1XrtOsState {
    return stage1_xrt_os_internal_state_from_config(stage1_xrt_os_default_config())
}

function stage1_xrt_os_new_with_config(config: Stage1XrtOsConfig) -> Result<Stage1XrtOsState, Stage1XrtOsError> {
    if stage1_xrt_os_internal_has_nul(config.program_name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid program name"))
    }
    if config.arguments.length() > STAGE1_XRT_OS_MAX_ARGUMENTS then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "new_with_config: too many arguments"))
    }
    let mutable index = 0
    while index < config.arguments.length() {
        if stage1_xrt_os_internal_has_nul(config.arguments[index]) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "new_with_config: invalid argument"))
        }
        index += 1
    }
    if config.environment.length() > STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "new_with_config: too many environment entries"))
    }
    index = 0
    while index < config.environment.length() {
        let entry = config.environment[index]
        if not stage1_xrt_os_internal_valid_env_name(entry.name) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "new_with_config: invalid environment variable name"))
        }
        if not stage1_xrt_os_internal_valid_env_value(entry.value) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "new_with_config: invalid environment variable value"))
        }
        index += 1
    }
    if stage1_xrt_os_internal_env_duplicate(config.environment, config.env_case_insensitive) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: duplicate environment variable name"))
    }
    if config.current_directory.length() == 0 or stage1_xrt_os_internal_has_nul(config.current_directory) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid current directory"))
    }
    if stage1_xrt_os_internal_has_nul(config.home_directory) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid home directory"))
    }
    if config.executable_path.length() == 0 or stage1_xrt_os_internal_has_nul(config.executable_path) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid executable path"))
    }
    if config.hostname.length() == 0 or stage1_xrt_os_internal_has_nul(config.hostname) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid hostname"))
    }
    if config.process_id < 1 or config.process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid process id"))
    }
    if config.parent_process_id < 0 or config.parent_process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid parent process id"))
    }
    if not stage1_xrt_os_internal_valid_page_size(config.page_size) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid page size"))
    }
    if config.user_id < 0 or config.effective_user_id < 0 or config.group_id < 0 or config.effective_group_id < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "new_with_config: invalid user or group id"))
    }
    if config.groups.length() > STAGE1_XRT_OS_MAX_GROUPS then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "new_with_config: too many groups"))
    }
    index = 0
    while index < config.groups.length() {
        if config.groups[index] < 0 then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "new_with_config: invalid group id"))
        }
        index += 1
    }
    return Result.ok(value: stage1_xrt_os_internal_state_from_config(config))
}

// ---------------------------------------------------------------- OS configuration setters

function stage1_xrt_os_set_program_name(mutable state: Stage1XrtOsState, name: string) -> Result<unit, Stage1XrtOsError> {
    if stage1_xrt_os_internal_has_nul(name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_program_name: invalid program name"))
    }
    state.program_name = name
    return Result.ok(value: ())
}

function stage1_xrt_os_set_arguments(mutable state: Stage1XrtOsState, arguments: [string]) -> Result<unit, Stage1XrtOsError> {
    if arguments.length() > STAGE1_XRT_OS_MAX_ARGUMENTS then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "set_arguments: too many arguments"))
    }
    let mutable index = 0
    while index < arguments.length() {
        if stage1_xrt_os_internal_has_nul(arguments[index]) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "set_arguments: invalid argument"))
        }
        index += 1
    }
    state.arguments = stage1_xrt_os_internal_copy_strings(arguments)
    return Result.ok(value: ())
}

function stage1_xrt_os_change_directory(mutable state: Stage1XrtOsState, path: string) -> Result<unit, Stage1XrtOsError> {
    if path.length() == 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "os.change_directory: path must not be empty"))
    }
    if stage1_xrt_os_internal_has_nul(path) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "os.change_directory: invalid path"))
    }
    state.current_directory = path
    state.directory_changes = stage1_xrt_os_internal_saturating_inc(state.directory_changes)
    return Result.ok(value: ())
}

function stage1_xrt_os_set_home_directory(mutable state: Stage1XrtOsState, path: string) -> Result<unit, Stage1XrtOsError> {
    if stage1_xrt_os_internal_has_nul(path) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_home_directory: invalid path"))
    }
    state.home_directory = path
    return Result.ok(value: ())
}

function stage1_xrt_os_set_executable_path(mutable state: Stage1XrtOsState, path: string) -> Result<unit, Stage1XrtOsError> {
    if path.length() == 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_executable_path: path must not be empty"))
    }
    if stage1_xrt_os_internal_has_nul(path) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_executable_path: invalid path"))
    }
    state.executable_path = path
    return Result.ok(value: ())
}

function stage1_xrt_os_set_hostname(mutable state: Stage1XrtOsState, name: string) -> Result<unit, Stage1XrtOsError> {
    if name.length() == 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_hostname: hostname must not be empty"))
    }
    if stage1_xrt_os_internal_has_nul(name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_hostname: invalid hostname"))
    }
    state.hostname = name
    return Result.ok(value: ())
}

function stage1_xrt_os_set_process_ids(mutable state: Stage1XrtOsState, process_id: integer, parent_process_id: integer) -> Result<unit, Stage1XrtOsError> {
    if process_id < 1 or process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_process_ids: invalid process id"))
    }
    if parent_process_id < 0 or parent_process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_process_ids: invalid parent process id"))
    }
    let mutable index = 0
    while index < state.processes.length() {
        if state.processes[index].used then {
            let child_pid = state.processes[index].pid
            if child_pid == process_id or child_pid == parent_process_id then {
                return Result.error(problem: stage1_xrt_os_internal_err_input(
                    "set_process_ids: process id collides with a child process"))
            }
        }
        index += 1
    }
    state.process_id = process_id
    state.parent_process_id = parent_process_id
    return Result.ok(value: ())
}

function stage1_xrt_os_set_page_size(mutable state: Stage1XrtOsState, size: integer) -> Result<unit, Stage1XrtOsError> {
    if not stage1_xrt_os_internal_valid_page_size(size) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_page_size: invalid page size"))
    }
    state.page_size = size
    return Result.ok(value: ())
}

function stage1_xrt_os_set_identity(mutable state: Stage1XrtOsState, user_id: integer, effective_user_id: integer, group_id: integer, effective_group_id: integer, groups: [integer]) -> Result<unit, Stage1XrtOsError> {
    if user_id < 0 or effective_user_id < 0 or group_id < 0 or effective_group_id < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "set_identity: invalid user or group id"))
    }
    if groups.length() > STAGE1_XRT_OS_MAX_GROUPS then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "set_identity: too many groups"))
    }
    let mutable index = 0
    while index < groups.length() {
        if groups[index] < 0 then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "set_identity: invalid group id"))
        }
        index += 1
    }
    state.user_id = user_id
    state.effective_user_id = effective_user_id
    state.group_id = group_id
    state.effective_group_id = effective_group_id
    state.groups = stage1_xrt_os_internal_copy_ints(groups)
    return Result.ok(value: ())
}

function stage1_xrt_os_set_clock(mutable state: Stage1XrtOsState, clock: Stage1XrtTimeClock) {
    state.clock = clock
}

// ---------------------------------------------------------------- OS queries

function stage1_xrt_os_program_name(state: Stage1XrtOsState) -> string {
    return state.program_name
}

function stage1_xrt_os_arguments(state: Stage1XrtOsState) -> [string] {
    return stage1_xrt_os_internal_copy_strings(state.arguments)
}

function stage1_xrt_os_current_directory(state: Stage1XrtOsState) -> string {
    return state.current_directory
}

function stage1_xrt_os_home_directory(state: Stage1XrtOsState) -> Option<string> {
    if state.home_directory.length() == 0 then {
        return Option.none
    }
    return Option.some(value: state.home_directory)
}

function stage1_xrt_os_executable_path(state: Stage1XrtOsState) -> string {
    return state.executable_path
}

function stage1_xrt_os_hostname(state: Stage1XrtOsState) -> string {
    return state.hostname
}

function stage1_xrt_os_process_id(state: Stage1XrtOsState) -> integer {
    return state.process_id
}

function stage1_xrt_os_parent_process_id(state: Stage1XrtOsState) -> integer {
    return state.parent_process_id
}

function stage1_xrt_os_page_size(state: Stage1XrtOsState) -> integer {
    return state.page_size
}

function stage1_xrt_os_user_id(state: Stage1XrtOsState) -> integer {
    return state.user_id
}

function stage1_xrt_os_effective_user_id(state: Stage1XrtOsState) -> integer {
    return state.effective_user_id
}

function stage1_xrt_os_group_id(state: Stage1XrtOsState) -> integer {
    return state.group_id
}

function stage1_xrt_os_effective_group_id(state: Stage1XrtOsState) -> integer {
    return state.effective_group_id
}

function stage1_xrt_os_groups(state: Stage1XrtOsState) -> [integer] {
    return stage1_xrt_os_internal_copy_ints(state.groups)
}

// ---------------------------------------------------------------- environment table

function stage1_xrt_os_environment(state: Stage1XrtOsState, name: string) -> Option<string> {
    let index = stage1_xrt_os_internal_env_find(
        state.environment, name, state.env_case_insensitive)
    if index < 0 then {
        return Option.none
    }
    return Option.some(value: state.environment[index].value)
}

function stage1_xrt_os_environment_contains(state: Stage1XrtOsState, name: string) -> boolean {
    return stage1_xrt_os_internal_env_find(
        state.environment, name, state.env_case_insensitive) >= 0
}

function stage1_xrt_os_environment_entries(state: Stage1XrtOsState) -> [Stage1XrtOsEnvEntry] {
    return stage1_xrt_os_internal_copy_entries(state.environment)
}

function stage1_xrt_os_environ(state: Stage1XrtOsState) -> [string] {
    let mutable out: [string] = []
    let mutable index = 0
    while index < state.environment.length() {
        let entry = state.environment[index]
        out.push(entry.name + "=" + entry.value)
        index += 1
    }
    return out
}

function stage1_xrt_os_set_environment(mutable state: Stage1XrtOsState, name: string, value: string) -> Result<unit, Stage1XrtOsError> {
    if not stage1_xrt_os_internal_valid_env_name(name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "os.set_environment: invalid environment variable name"))
    }
    if not stage1_xrt_os_internal_valid_env_value(value) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "os.set_environment: invalid environment variable value"))
    }
    let found = stage1_xrt_os_internal_env_find(
        state.environment, name, state.env_case_insensitive)
    if found >= 0 then {
        let existing = state.environment[found]
        state.environment[found] = Stage1XrtOsEnvEntry(name: existing.name, value: value)
    } else {
        if state.environment.length() >= STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
            return Result.error(problem: stage1_xrt_os_internal_err_range(
                "os.set_environment: too many environment entries"))
        }
        state.environment.push(Stage1XrtOsEnvEntry(name: name, value: value))
    }
    state.environment_sets = stage1_xrt_os_internal_saturating_inc(state.environment_sets)
    return Result.ok(value: ())
}

function stage1_xrt_os_remove_environment(mutable state: Stage1XrtOsState, name: string) -> Result<unit, Stage1XrtOsError> {
    if not stage1_xrt_os_internal_valid_env_name(name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "os.remove_environment: invalid environment variable name"))
    }
    state.environment = stage1_xrt_os_internal_env_without(
        state.environment, name, state.env_case_insensitive)
    state.environment_removes = stage1_xrt_os_internal_saturating_inc(state.environment_removes)
    return Result.ok(value: ())
}

function stage1_xrt_os_set_env_case_insensitive(mutable state: Stage1XrtOsState, flag: boolean) -> Result<unit, Stage1XrtOsError> {
    if flag == state.env_case_insensitive then {
        return Result.ok(value: ())
    }
    if flag and stage1_xrt_os_internal_env_duplicate(state.environment, true) then {
        return Result.error(problem: stage1_xrt_os_internal_err_state(
            "set_env_case_insensitive: environment contains names differing only by case"))
    }
    state.env_case_insensitive = flag
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- clock callbacks

function stage1_xrt_os_clock_monotonic_ns(mutable state: Stage1XrtOsState) -> integer {
    return stage1_xrt_os_internal_read_monotonic(state)
}

function stage1_xrt_os_clock_wall_ns(mutable state: Stage1XrtOsState) -> integer {
    return stage1_xrt_os_internal_read_wall(state)
}

function stage1_xrt_os_clock_sleep_ns(mutable state: Stage1XrtOsState, ns: integer) -> Result<unit, Stage1XrtOsError> {
    if ns < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "time.sleep: duration must not be negative: " + string(ns)))
    }
    if ns > 0 then {
        let sleep = state.clock.sleep_ns
        sleep(ns)
        state.sleeps = stage1_xrt_os_internal_saturating_inc(state.sleeps)
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- process spawn

function stage1_xrt_os_internal_spawn(mutable state: Stage1XrtOsState, spec: Stage1XrtOsSpawnSpec, flags: integer) -> Result<integer, Stage1XrtOsError> {
    if spec.program.length() == 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.spawn: program must not be empty"))
    }
    if stage1_xrt_os_internal_has_nul(spec.program) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.spawn: invalid program"))
    }
    if spec.arguments.length() > STAGE1_XRT_OS_MAX_ARGUMENTS then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.spawn: too many arguments"))
    }
    let mutable index = 0
    while index < spec.arguments.length() {
        if stage1_xrt_os_internal_has_nul(spec.arguments[index]) then {
            return Result.error(problem: stage1_xrt_os_internal_err_input(
                "process.spawn: invalid argument"))
        }
        index += 1
    }
    let mutable cwd = spec.working_directory
    if cwd.length() == 0 then {
        cwd = state.current_directory
    }
    if cwd.length() == 0 or stage1_xrt_os_internal_has_nul(cwd) then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.spawn: invalid working directory"))
    }
    if spec.exit_after_polls < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.spawn: exit_after_polls must not be negative"))
    }
    if flags < 0 or flags > STAGE1_XRT_OS_ALL_FLAGS then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.spawn: invalid flags " + string(flags)))
    }
    let mutable child_env: [Stage1XrtOsEnvEntry] = []
    when stage1_xrt_os_internal_resolve_environment(
        state, spec.environment, spec.env_clear) is {
        Result.ok(value: env) => { child_env = env }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable slot_index = -1
    index = 0
    while index < state.processes.length() {
        if slot_index < 0 and not state.processes[index].used then {
            slot_index = index
        }
        index += 1
    }
    if slot_index < 0 then {
        if state.processes.length() < STAGE1_XRT_OS_MAX_PROCESSES then {
            slot_index = state.processes.length()
        } else {
            return Result.error(problem: stage1_xrt_os_internal_err_io(
                "process.spawn: too many child processes"))
        }
    }
    let mutable pid = 0
    when stage1_xrt_os_internal_alloc_pid(state) is {
        Result.ok(value: allocated) => { pid = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let started = stage1_xrt_os_internal_read_monotonic(state)
    let mutable argv: [string] = []
    argv.push(spec.program)
    index = 0
    while index < spec.arguments.length() {
        argv.push(spec.arguments[index])
        index += 1
    }
    let mutable pgid = 0
    if (flags & STAGE1_XRT_OS_FLAG_NEW_GROUP) != 0 then {
        pgid = pid
    }
    let mutable stdin_open = false
    if (flags & STAGE1_XRT_OS_FLAG_STDIN) != 0 then {
        stdin_open = true
    }
    let mutable stdout_open = false
    if (flags & STAGE1_XRT_OS_FLAG_STDOUT) != 0 then {
        stdout_open = true
    }
    let mutable stderr_open = false
    if (flags & STAGE1_XRT_OS_FLAG_STDERR) != 0 then {
        stderr_open = true
    }
    let handle = slot_index + 1
    let proc = Stage1XrtOsProcess(
        handle: handle,
        used: true,
        pid: pid,
        program: spec.program,
        arguments: stage1_xrt_os_internal_copy_strings(spec.arguments),
        argv: argv,
        working_directory: cwd,
        environment: child_env,
        flags: flags,
        pgid: pgid,
        status: Stage1XrtOsProcessStatus.status_running,
        exit_kind: 0,
        exit_code: 0,
        stdin_open: stdin_open,
        stdout_open: stdout_open,
        stderr_open: stderr_open,
        stdin_data: [],
        stdout_data: [],
        stderr_data: [],
        stdout_cursor: 0,
        stderr_cursor: 0,
        polls_remaining: spec.exit_after_polls,
        behavior: spec.behavior,
        started_at_ns: started,
        ended_at_ns: 0,
        stdin_writes: 0,
        stdout_reads: 0,
        stderr_reads: 0)
    if slot_index == state.processes.length() then {
        state.processes.push(proc)
    } else {
        state.processes[slot_index] = proc
    }
    state.next_pid = pid + 1
    state.spawns = stage1_xrt_os_internal_saturating_inc(state.spawns)
    return Result.ok(value: handle)
}

function stage1_xrt_os_spawn_ex(mutable state: Stage1XrtOsState, spec: Stage1XrtOsSpawnSpec, flags: integer) -> Result<integer, Stage1XrtOsError> {
    let result = stage1_xrt_os_internal_spawn(state, spec, flags)
    when result is {
        Result.ok(value: handle) => { return Result.ok(value: handle) }
        Result.error(problem: e) => {
            state.spawn_failures = stage1_xrt_os_internal_saturating_inc(state.spawn_failures)
            return Result.error(problem: e)
        }
    }
    return result
}

function stage1_xrt_os_spawn(mutable state: Stage1XrtOsState, spec: Stage1XrtOsSpawnSpec) -> Result<integer, Stage1XrtOsError> {
    return stage1_xrt_os_spawn_ex(state, spec, STAGE1_XRT_OS_DEFAULT_SPAWN_FLAGS)
}

// ---------------------------------------------------------------- process queries

function stage1_xrt_os_process_pid(state: Stage1XrtOsState, handle: integer) -> Result<integer, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.id") is {
        Result.ok(value: index) => {
            return Result.ok(value: state.processes[index].pid)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.id: invalid process handle"))
}

function stage1_xrt_os_internal_process_info(proc: Stage1XrtOsProcess) -> Stage1XrtOsProcessInfo {
    return Stage1XrtOsProcessInfo(
        handle: proc.handle,
        pid: proc.pid,
        program: proc.program,
        arguments: stage1_xrt_os_internal_copy_strings(proc.arguments),
        argv: stage1_xrt_os_internal_copy_strings(proc.argv),
        working_directory: proc.working_directory,
        environment: stage1_xrt_os_internal_copy_entries(proc.environment),
        flags: proc.flags,
        pgid: proc.pgid,
        status: proc.status,
        exit_kind: proc.exit_kind,
        exit_code: proc.exit_code,
        stdin_open: proc.stdin_open,
        stdout_open: proc.stdout_open,
        stderr_open: proc.stderr_open,
        stdin_bytes: proc.stdin_data.length(),
        stdout_bytes: proc.stdout_data.length(),
        stderr_bytes: proc.stderr_data.length(),
        stdout_cursor: proc.stdout_cursor,
        stderr_cursor: proc.stderr_cursor,
        polls_remaining: proc.polls_remaining,
        started_at_ns: proc.started_at_ns,
        ended_at_ns: proc.ended_at_ns,
        stdin_writes: proc.stdin_writes,
        stdout_reads: proc.stdout_reads,
        stderr_reads: proc.stderr_reads)
}

function stage1_xrt_os_process_info(state: Stage1XrtOsState, handle: integer) -> Result<Stage1XrtOsProcessInfo, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.info") is {
        Result.ok(value: index) => {
            return Result.ok(value: stage1_xrt_os_internal_process_info(
                state.processes[index]))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.info: invalid process handle"))
}

function stage1_xrt_os_process_elapsed_ns(state: Stage1XrtOsState, handle: integer) -> Result<integer, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.elapsed") is {
        Result.ok(value: index) => {
            let proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) then {
                return Result.error(problem: stage1_xrt_os_internal_err_state(
                    "process.elapsed: process is still running"))
            }
            when stage1_xrt_os_internal_checked_sub(
                proc.ended_at_ns, proc.started_at_ns) is {
                Option.some(value: delta) => { return Result.ok(value: delta) }
                Option.none => {
                    return Result.error(problem: stage1_xrt_os_internal_err_range(
                        "process.elapsed: elapsed time out of range"))
                }
            }
            return Result.error(problem: stage1_xrt_os_internal_err_range(
                "process.elapsed: elapsed time out of range"))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.elapsed: invalid process handle"))
}

// ---------------------------------------------------------------- process I/O

function stage1_xrt_os_read_stdout(mutable state: Stage1XrtOsState, handle: integer, max_bytes: integer) -> Result<Bytes, Stage1XrtOsError> {
    if max_bytes <= 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.read: max_bytes must be positive"))
    }
    if max_bytes > STAGE1_XRT_OS_MAX_READ_BYTES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.read: max_bytes is too large"))
    }
    when stage1_xrt_os_internal_require_handle(state, handle, "process.read") is {
        Result.ok(value: index) => {
            let mutable proc = state.processes[index]
            proc.stdout_reads = stage1_xrt_os_internal_saturating_inc(proc.stdout_reads)
            state.stdout_reads = stage1_xrt_os_internal_saturating_inc(state.stdout_reads)
            if not proc.stdout_open then {
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            if stage1_xrt_os_internal_status_running(proc.status) then {
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            let remaining = proc.stdout_data.length() - proc.stdout_cursor
            if remaining <= 0 then {
                proc.stdout_open = false
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            let mutable take = max_bytes
            if take > remaining then {
                take = remaining
            }
            let out = bytes.new(take)
            let mutable offset = 0
            while offset < take {
                bytes.append(out, proc.stdout_data[proc.stdout_cursor + offset] & 255)
                offset += 1
            }
            proc.stdout_cursor += take
            if proc.stdout_cursor >= proc.stdout_data.length() then {
                proc.stdout_open = false
            }
            state.processes[index] = proc
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.read: invalid process handle"))
}

function stage1_xrt_os_read_stderr(mutable state: Stage1XrtOsState, handle: integer, max_bytes: integer) -> Result<Bytes, Stage1XrtOsError> {
    if max_bytes <= 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_input(
            "process.read: max_bytes must be positive"))
    }
    if max_bytes > STAGE1_XRT_OS_MAX_READ_BYTES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.read: max_bytes is too large"))
    }
    when stage1_xrt_os_internal_require_handle(state, handle, "process.read") is {
        Result.ok(value: index) => {
            let mutable proc = state.processes[index]
            proc.stderr_reads = stage1_xrt_os_internal_saturating_inc(proc.stderr_reads)
            state.stderr_reads = stage1_xrt_os_internal_saturating_inc(state.stderr_reads)
            if not proc.stderr_open then {
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            if stage1_xrt_os_internal_status_running(proc.status) then {
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            let remaining = proc.stderr_data.length() - proc.stderr_cursor
            if remaining <= 0 then {
                proc.stderr_open = false
                state.processes[index] = proc
                return Result.ok(value: bytes.new(0))
            }
            let mutable take = max_bytes
            if take > remaining then {
                take = remaining
            }
            let out = bytes.new(take)
            let mutable offset = 0
            while offset < take {
                bytes.append(out, proc.stderr_data[proc.stderr_cursor + offset] & 255)
                offset += 1
            }
            proc.stderr_cursor += take
            if proc.stderr_cursor >= proc.stderr_data.length() then {
                proc.stderr_open = false
            }
            state.processes[index] = proc
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.read: invalid process handle"))
}

function stage1_xrt_os_write_stdin(mutable state: Stage1XrtOsState, handle: integer, data: Bytes) -> Result<integer, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.write_stdin") is {
        Result.ok(value: index) => {
            let mutable proc = state.processes[index]
            if not proc.stdin_open then {
                return Result.error(problem: stage1_xrt_os_internal_err_state(
                    "process.write_stdin: stdin is closed"))
            }
            if not stage1_xrt_os_internal_status_running(proc.status) then {
                return Result.error(problem: stage1_xrt_os_internal_err_io(
                    "process.write_stdin: child stdin is closed"))
            }
            let count = bytes.length(data)
            let current = proc.stdin_data.length()
            if count > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES or current > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES - count then {
                return Result.error(problem: stage1_xrt_os_internal_err_range(
                    "process.write_stdin: stdin exceeds maximum stream size"))
            }
            let mutable offset = 0
            while offset < count {
                proc.stdin_data.push(stage1_xrt.byte_at(data, offset) & 255)
                offset += 1
            }
            proc.stdin_writes = stage1_xrt_os_internal_saturating_inc(proc.stdin_writes)
            state.processes[index] = proc
            state.stdin_writes = stage1_xrt_os_internal_saturating_inc(state.stdin_writes)
            state.stdin_bytes_written = stage1_xrt_os_internal_saturating_add(
                state.stdin_bytes_written, count)
            return Result.ok(value: count)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.write_stdin: invalid process handle"))
}

function stage1_xrt_os_close_stdin(mutable state: Stage1XrtOsState, handle: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.close_stdin") is {
        Result.ok(value: index) => {
            let mutable proc = state.processes[index]
            if proc.stdin_open then {
                proc.stdin_open = false
                state.processes[index] = proc
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.close_stdin: invalid process handle"))
}

// ---------------------------------------------------------------- process lifecycle

function stage1_xrt_os_wait(mutable state: Stage1XrtOsState, handle: integer) -> Result<Stage1XrtOsWaitResult, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.wait") is {
        Result.ok(value: index) => {
            state.waits = stage1_xrt_os_internal_saturating_inc(state.waits)
            let mutable proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) then {
                when stage1_xrt_os_internal_complete_process(state, index) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                proc = state.processes[index]
            }
            return Result.ok(value: Stage1XrtOsWaitResult(
                finished: true, kind: proc.exit_kind, code: proc.exit_code))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.wait: invalid process handle"))
}

function stage1_xrt_os_try_wait(mutable state: Stage1XrtOsState, handle: integer) -> Result<Stage1XrtOsWaitResult, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.try_wait") is {
        Result.ok(value: index) => {
            state.try_waits = stage1_xrt_os_internal_saturating_inc(state.try_waits)
            let mutable proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) then {
                if proc.polls_remaining > 0 then {
                    proc.polls_remaining -= 1
                    state.processes[index] = proc
                    return Result.ok(value: Stage1XrtOsWaitResult(
                        finished: false, kind: 0, code: 0))
                }
                when stage1_xrt_os_internal_complete_process(state, index) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                proc = state.processes[index]
            }
            return Result.ok(value: Stage1XrtOsWaitResult(
                finished: true, kind: proc.exit_kind, code: proc.exit_code))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.try_wait: invalid process handle"))
}

function stage1_xrt_os_kill(mutable state: Stage1XrtOsState, handle: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.kill") is {
        Result.ok(value: index) => {
            state.kills = stage1_xrt_os_internal_saturating_inc(state.kills)
            let proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) then {
                stage1_xrt_os_internal_finish_signal(
                    state, index, STAGE1_XRT_OS_KILL_SIGNAL)
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.kill: invalid process handle"))
}

function stage1_xrt_os_kill_tree(mutable state: Stage1XrtOsState, handle: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.kill_tree") is {
        Result.ok(value: index) => {
            state.kill_trees = stage1_xrt_os_internal_saturating_inc(state.kill_trees)
            let proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) then {
                stage1_xrt_os_internal_signal_target(
                    state, index, STAGE1_XRT_OS_KILL_SIGNAL)
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.kill_tree: invalid process handle"))
}

function stage1_xrt_os_signal_group(mutable state: Stage1XrtOsState, handle: integer, signal: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.signal_group") is {
        Result.ok(value: index) => {
            if signal < 0 or signal > STAGE1_XRT_OS_MAX_SIGNAL then {
                return Result.error(problem: stage1_xrt_os_internal_err_input(
                    "process.signal_group: invalid signal " + string(signal)))
            }
            state.signal_groups = stage1_xrt_os_internal_saturating_inc(state.signal_groups)
            let proc = state.processes[index]
            if stage1_xrt_os_internal_status_running(proc.status) and signal > 0 then {
                stage1_xrt_os_internal_signal_target(state, index, signal)
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.signal_group: invalid process handle"))
}

function stage1_xrt_os_group_leader(state: Stage1XrtOsState, handle: integer) -> Result<integer, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.group_leader") is {
        Result.ok(value: index) => {
            return Result.ok(value: state.processes[index].pgid)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.group_leader: invalid process handle"))
}

function stage1_xrt_os_setpgid(mutable state: Stage1XrtOsState, handle: integer, pgid: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.setpgid") is {
        Result.ok(value: index) => {
            if pgid < 0 then {
                return Result.error(problem: stage1_xrt_os_internal_err_input(
                    "process.setpgid: invalid process group id " + string(pgid)))
            }
            let proc = state.processes[index]
            if not stage1_xrt_os_internal_status_running(proc.status) then {
                return Result.error(problem: stage1_xrt_os_internal_err_state(
                    "process.setpgid: process has exited"))
            }
            let mutable updated = proc
            if pgid == 0 then {
                updated.pgid = proc.pid
            } else {
                updated.pgid = pgid
            }
            state.processes[index] = updated
            state.group_changes = stage1_xrt_os_internal_saturating_inc(state.group_changes)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.setpgid: invalid process handle"))
}

function stage1_xrt_os_destroy(mutable state: Stage1XrtOsState, handle: integer) -> Result<unit, Stage1XrtOsError> {
    when stage1_xrt_os_internal_require_handle(state, handle, "process.destroy") is {
        Result.ok(value: index) => {
            state.processes[index] = stage1_xrt_os_internal_tombstone(handle)
            state.destroys = stage1_xrt_os_internal_saturating_inc(state.destroys)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_os_internal_err_state(
        "process.destroy: invalid process handle"))
}

// ---------------------------------------------------------------- convenience runners

function stage1_xrt_os_scripted_spec(program: string, arguments: [string], stdout_data: [integer], stderr_data: [integer], exit_code: integer, exit_signal: integer, exit_after_polls: integer) -> Stage1XrtOsSpawnSpec {
    let out_copy = stage1_xrt_os_internal_copy_ints(stdout_data)
    let err_copy = stage1_xrt_os_internal_copy_ints(stderr_data)
    return Stage1XrtOsSpawnSpec(
        program: program,
        arguments: stage1_xrt_os_internal_copy_strings(arguments),
        working_directory: "",
        environment: [],
        env_clear: false,
        exit_after_polls: exit_after_polls,
        behavior: function(input: Stage1XrtOsChildInput) -> Stage1XrtOsChildResult {
            return Stage1XrtOsChildResult(
                stdout_data: stage1_xrt_os_internal_copy_ints(out_copy),
                stderr_data: stage1_xrt_os_internal_copy_ints(err_copy),
                exit_code: exit_code,
                exit_signal: exit_signal)
        })
}

function stage1_xrt_os_echo_spec(program: string, arguments: [string], exit_after_polls: integer) -> Stage1XrtOsSpawnSpec {
    return Stage1XrtOsSpawnSpec(
        program: program,
        arguments: stage1_xrt_os_internal_copy_strings(arguments),
        working_directory: "",
        environment: [],
        env_clear: false,
        exit_after_polls: exit_after_polls,
        behavior: function(input: Stage1XrtOsChildInput) -> Stage1XrtOsChildResult {
            return Stage1XrtOsChildResult(
                stdout_data: stage1_xrt_os_internal_copy_ints(input.stdin_data),
                stderr_data: [],
                exit_code: 0,
                exit_signal: 0)
        })
}

function stage1_xrt_os_internal_destroy_quietly(mutable state: Stage1XrtOsState, handle: integer) {
    when stage1_xrt_os_destroy(state, handle) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_xrt_os_run(mutable state: Stage1XrtOsState, program: string, arguments: [string], stdin_data: Bytes, working_directory: string, behavior: function(Stage1XrtOsChildInput) -> Stage1XrtOsChildResult) -> Result<Stage1XrtOsRunOutput, Stage1XrtOsError> {
    if bytes.length(stdin_data) > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES then {
        return Result.error(problem: stage1_xrt_os_internal_err_range(
            "process.run: stdin exceeds maximum stream size"))
    }
    let spec = Stage1XrtOsSpawnSpec(
        program: program,
        arguments: arguments,
        working_directory: working_directory,
        environment: [],
        env_clear: false,
        exit_after_polls: 0,
        behavior: behavior)
    let mutable handle = 0
    when stage1_xrt_os_spawn_ex(
        state, spec, STAGE1_XRT_OS_DEFAULT_SPAWN_FLAGS) is {
        Result.ok(value: spawned) => { handle = spawned }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if bytes.length(stdin_data) > 0 then {
        when stage1_xrt_os_write_stdin(state, handle, stdin_data) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                stage1_xrt_os_internal_destroy_quietly(state, handle)
                return Result.error(problem: e)
            }
        }
    }
    when stage1_xrt_os_close_stdin(state, handle) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            stage1_xrt_os_internal_destroy_quietly(state, handle)
            return Result.error(problem: e)
        }
    }
    let mutable wait_kind = 0
    let mutable wait_code = 0
    when stage1_xrt_os_wait(state, handle) is {
        Result.ok(value: outcome) => {
            wait_kind = outcome.kind
            wait_code = outcome.code
        }
        Result.error(problem: e) => {
            stage1_xrt_os_internal_destroy_quietly(state, handle)
            return Result.error(problem: e)
        }
    }
    let mutable out_bytes: [integer] = []
    let mutable out_done = false
    while not out_done {
        when stage1_xrt_os_read_stdout(
            state, handle, STAGE1_XRT_OS_READ_CHUNK_BYTES) is {
            Result.ok(value: chunk) => {
                let count = bytes.length(chunk)
                if count == 0 then {
                    out_done = true
                } else {
                    let mutable index = 0
                    while index < count {
                        out_bytes.push(stage1_xrt.byte_at(chunk, index) & 255)
                        index += 1
                    }
                }
            }
            Result.error(problem: e) => {
                stage1_xrt_os_internal_destroy_quietly(state, handle)
                return Result.error(problem: e)
            }
        }
    }
    let mutable err_bytes: [integer] = []
    let mutable err_done = false
    while not err_done {
        when stage1_xrt_os_read_stderr(
            state, handle, STAGE1_XRT_OS_READ_CHUNK_BYTES) is {
            Result.ok(value: chunk) => {
                let count = bytes.length(chunk)
                if count == 0 then {
                    err_done = true
                } else {
                    let mutable index = 0
                    while index < count {
                        err_bytes.push(stage1_xrt.byte_at(chunk, index) & 255)
                        index += 1
                    }
                }
            }
            Result.error(problem: e) => {
                stage1_xrt_os_internal_destroy_quietly(state, handle)
                return Result.error(problem: e)
            }
        }
    }
    when stage1_xrt_os_destroy(state, handle) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable final_status = Stage1XrtOsProcessStatus.status_exited(code: 0)
    if wait_kind == 1 then {
        final_status = Stage1XrtOsProcessStatus.status_signaled(signal: wait_code)
    } else {
        final_status = Stage1XrtOsProcessStatus.status_exited(code: wait_code)
    }
    return Result.ok(value: Stage1XrtOsRunOutput(
        status: final_status,
        stdout_data: stage1_xrt_os_internal_list_to_bytes(out_bytes),
        stderr_data: stage1_xrt_os_internal_list_to_bytes(err_bytes)))
}

function stage1_xrt_os_shell(command: string) -> Result<integer, Stage1XrtOsError> {
    return Result.error(problem: stage1_xrt_os_internal_err_unsupported(
        "process.shell is not modeled: no shell interpreter"))
}

// ---------------------------------------------------------------- stats, snapshot, verify

function stage1_xrt_os_stats(state: Stage1XrtOsState) -> Stage1XrtOsStats {
    let mutable used_count = 0
    let mutable running_count = 0
    let mutable exited_count = 0
    let mutable signaled_count = 0
    let mutable index = 0
    while index < state.processes.length() {
        let proc = state.processes[index]
        if proc.used then {
            used_count += 1
            when proc.status is {
                Stage1XrtOsProcessStatus.status_running => { running_count += 1 }
                Stage1XrtOsProcessStatus.status_exited(code: _) => { exited_count += 1 }
                Stage1XrtOsProcessStatus.status_signaled(signal: _) => { signaled_count += 1 }
            }
        }
        index += 1
    }
    return Stage1XrtOsStats(
        environment_entries: state.environment.length(),
        environment_sets: state.environment_sets,
        environment_removes: state.environment_removes,
        directory_changes: state.directory_changes,
        process_slots: state.processes.length(),
        processes_used: used_count,
        processes_running: running_count,
        processes_exited: exited_count,
        processes_signaled: signaled_count,
        spawns: state.spawns,
        spawn_failures: state.spawn_failures,
        child_runs: state.child_runs,
        waits: state.waits,
        try_waits: state.try_waits,
        kills: state.kills,
        kill_trees: state.kill_trees,
        signal_groups: state.signal_groups,
        group_changes: state.group_changes,
        destroys: state.destroys,
        stdin_writes: state.stdin_writes,
        stdout_reads: state.stdout_reads,
        stderr_reads: state.stderr_reads,
        stdin_bytes_written: state.stdin_bytes_written,
        stdout_bytes_captured: state.stdout_bytes_captured,
        stderr_bytes_captured: state.stderr_bytes_captured,
        clock_reads: state.clock_reads,
        sleeps: state.sleeps,
        next_pid: state.next_pid)
}

function stage1_xrt_os_snapshot(state: Stage1XrtOsState) -> Stage1XrtOsSnapshot {
    let mutable procs: [Stage1XrtOsProcessInfo] = []
    let mutable index = 0
    while index < state.processes.length() {
        if state.processes[index].used then {
            procs.push(stage1_xrt_os_internal_process_info(state.processes[index]))
        }
        index += 1
    }
    return Stage1XrtOsSnapshot(
        program_name: state.program_name,
        arguments: stage1_xrt_os_internal_copy_strings(state.arguments),
        environment: stage1_xrt_os_internal_copy_entries(state.environment),
        env_case_insensitive: state.env_case_insensitive,
        current_directory: state.current_directory,
        home_directory: state.home_directory,
        executable_path: state.executable_path,
        hostname: state.hostname,
        process_id: state.process_id,
        parent_process_id: state.parent_process_id,
        page_size: state.page_size,
        user_id: state.user_id,
        effective_user_id: state.effective_user_id,
        group_id: state.group_id,
        effective_group_id: state.effective_group_id,
        groups: stage1_xrt_os_internal_copy_ints(state.groups),
        next_pid: state.next_pid,
        processes: procs)
}

function stage1_xrt_os_internal_snap_int(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt.buf_append_i64(buf, value)
    stage1_xrt.buf_append_byte(buf, 59)
}

function stage1_xrt_os_internal_snap_bool(mutable buf: Stage1XrtBuffer, value: boolean) {
    if value then {
        stage1_xrt.buf_append_byte(buf, 49)
    } else {
        stage1_xrt.buf_append_byte(buf, 48)
    }
    stage1_xrt.buf_append_byte(buf, 59)
}

function stage1_xrt_os_internal_snap_text(mutable buf: Stage1XrtBuffer, text: string) {
    stage1_xrt.buf_append_i64(buf, text.length())
    stage1_xrt.buf_append_byte(buf, 58)
    stage1_xrt.buf_append_string(buf, text)
    stage1_xrt.buf_append_byte(buf, 59)
}

function stage1_xrt_os_internal_snap_env(mutable buf: Stage1XrtBuffer, entries: [Stage1XrtOsEnvEntry]) {
    stage1_xrt.buf_append_string(buf, "env=")
    stage1_xrt_os_internal_snap_int(buf, entries.length())
    stage1_xrt.buf_append_string(buf, "[")
    let mutable index = 0
    while index < entries.length() {
        stage1_xrt_os_internal_snap_text(buf, entries[index].name)
        stage1_xrt_os_internal_snap_text(buf, entries[index].value)
        index += 1
    }
    stage1_xrt.buf_append_string(buf, "]")
}

function stage1_xrt_os_internal_snap_strings(mutable buf: Stage1XrtBuffer, items: [string]) {
    stage1_xrt_os_internal_snap_int(buf, items.length())
    stage1_xrt.buf_append_string(buf, "[")
    let mutable index = 0
    while index < items.length() {
        stage1_xrt_os_internal_snap_text(buf, items[index])
        index += 1
    }
    stage1_xrt.buf_append_string(buf, "]")
}

function stage1_xrt_os_internal_snap_process(mutable buf: Stage1XrtBuffer, info: Stage1XrtOsProcessInfo) {
    stage1_xrt.buf_append_string(buf, "proc(")
    stage1_xrt.buf_append_string(buf, "handle=")
    stage1_xrt_os_internal_snap_int(buf, info.handle)
    stage1_xrt.buf_append_string(buf, "pid=")
    stage1_xrt_os_internal_snap_int(buf, info.pid)
    stage1_xrt.buf_append_string(buf, "program=")
    stage1_xrt_os_internal_snap_text(buf, info.program)
    stage1_xrt.buf_append_string(buf, "args=")
    stage1_xrt_os_internal_snap_strings(buf, info.arguments)
    stage1_xrt.buf_append_string(buf, "cwd=")
    stage1_xrt_os_internal_snap_text(buf, info.working_directory)
    stage1_xrt_os_internal_snap_env(buf, info.environment)
    stage1_xrt.buf_append_string(buf, "flags=")
    stage1_xrt_os_internal_snap_int(buf, info.flags)
    stage1_xrt.buf_append_string(buf, "pgid=")
    stage1_xrt_os_internal_snap_int(buf, info.pgid)
    stage1_xrt.buf_append_string(buf, "kind=")
    stage1_xrt_os_internal_snap_int(buf, info.exit_kind)
    stage1_xrt.buf_append_string(buf, "code=")
    stage1_xrt_os_internal_snap_int(buf, info.exit_code)
    stage1_xrt.buf_append_string(buf, "in_open=")
    stage1_xrt_os_internal_snap_bool(buf, info.stdin_open)
    stage1_xrt.buf_append_string(buf, "out_open=")
    stage1_xrt_os_internal_snap_bool(buf, info.stdout_open)
    stage1_xrt.buf_append_string(buf, "err_open=")
    stage1_xrt_os_internal_snap_bool(buf, info.stderr_open)
    stage1_xrt.buf_append_string(buf, "in_len=")
    stage1_xrt_os_internal_snap_int(buf, info.stdin_bytes)
    stage1_xrt.buf_append_string(buf, "out_len=")
    stage1_xrt_os_internal_snap_int(buf, info.stdout_bytes)
    stage1_xrt.buf_append_string(buf, "err_len=")
    stage1_xrt_os_internal_snap_int(buf, info.stderr_bytes)
    stage1_xrt.buf_append_string(buf, "out_cur=")
    stage1_xrt_os_internal_snap_int(buf, info.stdout_cursor)
    stage1_xrt.buf_append_string(buf, "err_cur=")
    stage1_xrt_os_internal_snap_int(buf, info.stderr_cursor)
    stage1_xrt.buf_append_string(buf, "polls=")
    stage1_xrt_os_internal_snap_int(buf, info.polls_remaining)
    stage1_xrt.buf_append_string(buf, "started=")
    stage1_xrt_os_internal_snap_int(buf, info.started_at_ns)
    stage1_xrt.buf_append_string(buf, "ended=")
    stage1_xrt_os_internal_snap_int(buf, info.ended_at_ns)
    stage1_xrt.buf_append_string(buf, "in_writes=")
    stage1_xrt_os_internal_snap_int(buf, info.stdin_writes)
    stage1_xrt.buf_append_string(buf, "out_reads=")
    stage1_xrt_os_internal_snap_int(buf, info.stdout_reads)
    stage1_xrt.buf_append_string(buf, "err_reads=")
    stage1_xrt_os_internal_snap_int(buf, info.stderr_reads)
    stage1_xrt.buf_append_string(buf, ")")
}

function stage1_xrt_os_snapshot_text(state: Stage1XrtOsState) -> string {
    let snap = stage1_xrt_os_snapshot(state)
    let mutable buf = stage1_xrt.buf_new(256)
    stage1_xrt.buf_append_string(buf, "xrt_os(")
    stage1_xrt.buf_append_string(buf, "program=")
    stage1_xrt_os_internal_snap_text(buf, snap.program_name)
    stage1_xrt.buf_append_string(buf, "args=")
    stage1_xrt_os_internal_snap_strings(buf, snap.arguments)
    stage1_xrt.buf_append_string(buf, "env_ci=")
    stage1_xrt_os_internal_snap_bool(buf, snap.env_case_insensitive)
    stage1_xrt_os_internal_snap_env(buf, snap.environment)
    stage1_xrt.buf_append_string(buf, "cwd=")
    stage1_xrt_os_internal_snap_text(buf, snap.current_directory)
    stage1_xrt.buf_append_string(buf, "home=")
    stage1_xrt_os_internal_snap_text(buf, snap.home_directory)
    stage1_xrt.buf_append_string(buf, "exe=")
    stage1_xrt_os_internal_snap_text(buf, snap.executable_path)
    stage1_xrt.buf_append_string(buf, "host=")
    stage1_xrt_os_internal_snap_text(buf, snap.hostname)
    stage1_xrt.buf_append_string(buf, "pid=")
    stage1_xrt_os_internal_snap_int(buf, snap.process_id)
    stage1_xrt.buf_append_string(buf, "ppid=")
    stage1_xrt_os_internal_snap_int(buf, snap.parent_process_id)
    stage1_xrt.buf_append_string(buf, "page=")
    stage1_xrt_os_internal_snap_int(buf, snap.page_size)
    stage1_xrt.buf_append_string(buf, "uid=")
    stage1_xrt_os_internal_snap_int(buf, snap.user_id)
    stage1_xrt.buf_append_string(buf, "euid=")
    stage1_xrt_os_internal_snap_int(buf, snap.effective_user_id)
    stage1_xrt.buf_append_string(buf, "gid=")
    stage1_xrt_os_internal_snap_int(buf, snap.group_id)
    stage1_xrt.buf_append_string(buf, "egid=")
    stage1_xrt_os_internal_snap_int(buf, snap.effective_group_id)
    stage1_xrt.buf_append_string(buf, "groups=")
    stage1_xrt_os_internal_snap_int(buf, snap.groups.length())
    stage1_xrt.buf_append_string(buf, "[")
    let mutable index = 0
    while index < snap.groups.length() {
        stage1_xrt_os_internal_snap_int(buf, snap.groups[index])
        index += 1
    }
    stage1_xrt.buf_append_string(buf, "]")
    stage1_xrt.buf_append_string(buf, "next_pid=")
    stage1_xrt_os_internal_snap_int(buf, snap.next_pid)
    stage1_xrt.buf_append_string(buf, "procs=")
    stage1_xrt_os_internal_snap_int(buf, snap.processes.length())
    stage1_xrt.buf_append_string(buf, "[")
    index = 0
    while index < snap.processes.length() {
        stage1_xrt_os_internal_snap_process(buf, snap.processes[index])
        index += 1
    }
    stage1_xrt.buf_append_string(buf, "]")
    stage1_xrt.buf_append_string(buf, ")")
    when stage1_xrt.buf_to_string(buf) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

function stage1_xrt_os_verify(state: Stage1XrtOsState) -> Result<unit, Stage1XrtOsError> {
    if stage1_xrt_os_internal_has_nul(state.program_name) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "program_name contains NUL"))
    }
    if state.arguments.length() > STAGE1_XRT_OS_MAX_ARGUMENTS then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "too many arguments"))
    }
    let mutable index = 0
    while index < state.arguments.length() {
        if stage1_xrt_os_internal_has_nul(state.arguments[index]) then {
            return Result.error(problem: stage1_xrt_os_internal_err_verify(
                "argument " + string(index) + " contains NUL"))
        }
        index += 1
    }
    if state.environment.length() > STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "too many environment entries"))
    }
    index = 0
    while index < state.environment.length() {
        let entry = state.environment[index]
        if not stage1_xrt_os_internal_valid_env_name(entry.name) then {
            return Result.error(problem: stage1_xrt_os_internal_err_verify(
                "environment entry " + string(index) + " has invalid name"))
        }
        if not stage1_xrt_os_internal_valid_env_value(entry.value) then {
            return Result.error(problem: stage1_xrt_os_internal_err_verify(
                "environment entry " + string(index) + " has invalid value"))
        }
        index += 1
    }
    if stage1_xrt_os_internal_env_duplicate( state.environment, state.env_case_insensitive) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "duplicate environment variable name"))
    }
    if state.current_directory.length() == 0 or stage1_xrt_os_internal_has_nul(state.current_directory) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid current directory"))
    }
    if stage1_xrt_os_internal_has_nul(state.home_directory) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid home directory"))
    }
    if state.executable_path.length() == 0 or stage1_xrt_os_internal_has_nul(state.executable_path) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid executable path"))
    }
    if state.hostname.length() == 0 or stage1_xrt_os_internal_has_nul(state.hostname) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid hostname"))
    }
    if state.process_id < 1 or state.process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid process id"))
    }
    if state.parent_process_id < 0 or state.parent_process_id >= STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid parent process id"))
    }
    if not stage1_xrt_os_internal_valid_page_size(state.page_size) then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid page size"))
    }
    if state.user_id < 0 or state.effective_user_id < 0 or state.group_id < 0 or state.effective_group_id < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "negative user or group id"))
    }
    if state.groups.length() > STAGE1_XRT_OS_MAX_GROUPS then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "too many groups"))
    }
    index = 0
    while index < state.groups.length() {
        if state.groups[index] < 0 then {
            return Result.error(problem: stage1_xrt_os_internal_err_verify(
                "negative group id at index " + string(index)))
        }
        index += 1
    }
    if state.next_pid < 1 or state.next_pid > STAGE1_XRT_OS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "invalid next_pid"))
    }
    if state.environment_sets < 0 or state.environment_removes < 0 or state.directory_changes < 0 or state.spawns < 0 or state.spawn_failures < 0 or state.child_runs < 0 or state.waits < 0 or state.try_waits < 0 or state.kills < 0 or state.kill_trees < 0 or state.signal_groups < 0 or state.group_changes < 0 or state.destroys < 0 or state.stdin_writes < 0 or state.stdout_reads < 0 or state.stderr_reads < 0 or state.stdin_bytes_written < 0 or state.stdout_bytes_captured < 0 or state.stderr_bytes_captured < 0 or state.clock_reads < 0 or state.sleeps < 0 then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "negative statistics counter"))
    }
    if state.processes.length() > STAGE1_XRT_OS_MAX_PROCESSES then {
        return Result.error(problem: stage1_xrt_os_internal_err_verify(
            "too many process slots"))
    }
    index = 0
    while index < state.processes.length() {
        let proc = state.processes[index]
        let label = "process slot " + string(index + 1)
        if proc.handle != index + 1 then {
            return Result.error(problem: stage1_xrt_os_internal_err_verify(
                label + " has handle " + string(proc.handle)))
        }
        if not proc.used then {
            if proc.pid != 0 or proc.program != "" or proc.arguments.length() != 0 or proc.argv.length() != 0 or proc.working_directory != "" or proc.environment.length() != 0 or proc.flags != 0 or proc.pgid != 0 or proc.stdin_open or proc.stdout_open or proc.stderr_open or proc.stdin_data.length() != 0 or proc.stdout_data.length() != 0 or proc.stderr_data.length() != 0 or proc.stdout_cursor != 0 or proc.stderr_cursor != 0 or proc.polls_remaining != 0 or proc.started_at_ns != 0 or proc.ended_at_ns != 0 then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " is unused but not a tombstone"))
            }
        } else {
            if proc.pid < 1 or proc.pid >= state.next_pid then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has invalid pid " + string(proc.pid)))
            }
            if proc.pid == state.process_id or proc.pid == state.parent_process_id then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " pid collides with the modeled current process"))
            }
            let mutable j = index + 1
            while j < state.processes.length() {
                if state.processes[j].used and state.processes[j].pid == proc.pid then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " pid " + string(proc.pid) + " is duplicated"))
                }
                j += 1
            }
            if proc.program.length() == 0 or stage1_xrt_os_internal_has_nul(proc.program) then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has invalid program"))
            }
            if proc.arguments.length() > STAGE1_XRT_OS_MAX_ARGUMENTS then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has too many arguments"))
            }
            j = 0
            while j < proc.arguments.length() {
                if stage1_xrt_os_internal_has_nul(proc.arguments[j]) then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " argument " + string(j) + " contains NUL"))
                }
                j += 1
            }
            if proc.argv.length() != proc.arguments.length() + 1 then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " argv length mismatch"))
            }
            if proc.argv.length() > 0 and proc.argv[0] != proc.program then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " argv[0] does not match program"))
            }
            j = 0
            while j < proc.arguments.length() {
                if j + 1 >= proc.argv.length() or proc.argv[j + 1] != proc.arguments[j] then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " argv does not match arguments"))
                }
                j += 1
            }
            if proc.working_directory.length() == 0 or stage1_xrt_os_internal_has_nul(proc.working_directory) then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has invalid working directory"))
            }
            if proc.environment.length() > STAGE1_XRT_OS_MAX_ENVIRONMENT_ENTRIES then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has too many environment entries"))
            }
            j = 0
            while j < proc.environment.length() {
                let entry = proc.environment[j]
                if not stage1_xrt_os_internal_valid_env_name(entry.name) or not stage1_xrt_os_internal_valid_env_value(entry.value) then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " environment entry " + string(j) + " is invalid"))
                }
                j += 1
            }
            if stage1_xrt_os_internal_env_duplicate( proc.environment, state.env_case_insensitive) then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has duplicate environment names"))
            }
            if proc.flags < 0 or proc.flags > STAGE1_XRT_OS_ALL_FLAGS then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has invalid flags"))
            }
            if proc.pgid < 0 then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has negative pgid"))
            }
            let running = stage1_xrt_os_internal_status_running(proc.status)
            when proc.status is {
                Stage1XrtOsProcessStatus.status_running => {
                    if proc.exit_kind != 0 or proc.exit_code != 0 then {
                        return Result.error(problem: stage1_xrt_os_internal_err_verify(
                            label + " running process has nonzero exit status"))
                    }
                }
                Stage1XrtOsProcessStatus.status_exited(code: exit_code) => {
                    if exit_code < 0 or exit_code > STAGE1_XRT_OS_MAX_EXIT_CODE then {
                        return Result.error(problem: stage1_xrt_os_internal_err_verify(
                            label + " exited code out of range"))
                    }
                    if proc.exit_kind != 0 or proc.exit_code != exit_code then {
                        return Result.error(problem: stage1_xrt_os_internal_err_verify(
                            label + " exit status mismatch"))
                    }
                }
                Stage1XrtOsProcessStatus.status_signaled(signal: signal) => {
                    if signal < 1 or signal > STAGE1_XRT_OS_MAX_SIGNAL then {
                        return Result.error(problem: stage1_xrt_os_internal_err_verify(
                            label + " signal out of range"))
                    }
                    if proc.exit_kind != 1 or proc.exit_code != signal then {
                        return Result.error(problem: stage1_xrt_os_internal_err_verify(
                            label + " signal status mismatch"))
                    }
                }
            }
            if proc.stdin_data.length() > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES or proc.stdout_data.length() > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES or proc.stderr_data.length() > STAGE1_XRT_OS_MAX_PROCESS_STREAM_BYTES then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " stream exceeds maximum size"))
            }
            if not stage1_xrt_os_internal_valid_bytes(proc.stdin_data) or not stage1_xrt_os_internal_valid_bytes(proc.stdout_data) or not stage1_xrt_os_internal_valid_bytes(proc.stderr_data) then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " stream contains a non-byte value"))
            }
            if proc.stdout_cursor < 0 or proc.stdout_cursor > proc.stdout_data.length() then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " stdout cursor out of range"))
            }
            if proc.stderr_cursor < 0 or proc.stderr_cursor > proc.stderr_data.length() then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " stderr cursor out of range"))
            }
            let stdout_flag = (proc.flags & STAGE1_XRT_OS_FLAG_STDOUT) != 0
            if not stdout_flag then {
                if proc.stdout_open or proc.stdout_data.length() != 0 or proc.stdout_cursor != 0 then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " stdout present without stdout pipe flag"))
                }
            } else if running then {
                if not proc.stdout_open or proc.stdout_data.length() != 0 or proc.stdout_cursor != 0 then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " running stdout pipe state is invalid"))
                }
            } else {
                let expected_open = proc.stdout_cursor < proc.stdout_data.length()
                if proc.stdout_open != expected_open then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " stdout open state is invalid"))
                }
            }
            let stderr_flag = (proc.flags & STAGE1_XRT_OS_FLAG_STDERR) != 0
            if not stderr_flag then {
                if proc.stderr_open or proc.stderr_data.length() != 0 or proc.stderr_cursor != 0 then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " stderr present without stderr pipe flag"))
                }
            } else if running then {
                if not proc.stderr_open or proc.stderr_data.length() != 0 or proc.stderr_cursor != 0 then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " running stderr pipe state is invalid"))
                }
            } else {
                let expected_open = proc.stderr_cursor < proc.stderr_data.length()
                if proc.stderr_open != expected_open then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " stderr open state is invalid"))
                }
            }
            if (proc.flags & STAGE1_XRT_OS_FLAG_STDIN) == 0 then {
                if proc.stdin_open or proc.stdin_data.length() != 0 or proc.stdin_writes != 0 then {
                    return Result.error(problem: stage1_xrt_os_internal_err_verify(
                        label + " stdin present without stdin pipe flag"))
                }
            }
            if proc.polls_remaining < 0 or proc.stdin_writes < 0 or proc.stdout_reads < 0 or proc.stderr_reads < 0 then {
                return Result.error(problem: stage1_xrt_os_internal_err_verify(
                    label + " has a negative counter"))
            }
        }
        index += 1
    }
    return Result.ok(value: ())
}
