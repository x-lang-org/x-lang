// X stage1 runtime-core pure-X I/O primitives prototype (module stage1_xrt_io)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X model
// of the `_runtime_io_*` C runtime primitive family (stdin/stdout/stderr,
// read, write, seek, tell, eof, error, clear_error, ungetc, flush, close,
// is_closed, read_line, from_fd, fd).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_io_smoke.x`.  It performs NO real OS/file/socket
// I/O, does not replace any C symbol, and does not change the compiler or
// runtime.  Handles are table indices into ordinary X records/lists, not OS
// file descriptors.
//
// Design constraints:
//   - Pure X source only; imports `bytes` (the stdlib Bytes boundary type) and
//     `stage1_xrt` (shared Stage1XrtError, byte_at, string_to_bytes).  No
//     third-party dependencies and no `_runtime_io_*` calls.
//   - Deterministic: no clocks, randomness, hash maps, locale, host files,
//     sockets, or thread state.  Handles, cursor positions, bytes, counters,
//     and error messages depend only on the call sequence.
//   - No panics: invalid arguments, closed/invalid handles, unsupported
//     operations, and modeled size limits return Result.error with
//     deterministic messages.  The C runtime panics or returns errno text
//     instead.
//   - Single-threaded; callers must mutate tables only through this API.
//
// Runtime mapping table (all entries wired through the pure-X runtime assembly, Round 3):
//
//   C runtime primitive                         pure-X replacement
//   ------------------------------------------  -----------------------------------------
//   _runtime_io_stdin()                         stage1_xrt_io.stdin() -> 1
//   _runtime_io_stdout()                        stage1_xrt_io.stdout() -> 2
//   _runtime_io_stderr()                        stage1_xrt_io.stderr() -> 3
//   _runtime_io_read(handle, max_bytes)         stage1_xrt_io.read(table, handle, max_bytes)
//   _runtime_io_write(handle, bytes)            stage1_xrt_io.write(table, handle, bytes)
//   _runtime_io_seek(handle, offset, whence)    stage1_xrt_io.seek(table, handle, offset, whence)
//   _runtime_io_tell(handle)                    stage1_xrt_io.tell(table, handle)
//   _runtime_io_eof(handle)                     stage1_xrt_io.eof(table, handle)
//   _runtime_io_error(handle)                   stage1_xrt_io.error(table, handle)
//   _runtime_io_clear_error(handle)             stage1_xrt_io.clear_error(table, handle)
//   _runtime_io_ungetc(handle, byte)            stage1_xrt_io.ungetc(table, handle, byte)
//   _runtime_io_flush(handle)                   stage1_xrt_io.flush(table, handle)
//   _runtime_io_close(handle)                   stage1_xrt_io.close(table, handle)
//   _runtime_io_is_closed(handle)               stage1_xrt_io.is_closed(table, handle)
//   _runtime_io_read_line(handle)               stage1_xrt_io.read_line(table, handle)
//   _runtime_io_from_fd(fd)                     stage1_xrt_io.from_fd(table, fd)
//   _runtime_io_fd(handle)                      stage1_xrt_io.fd(table, handle)
//
// Model-only helpers (no C runtime counterpart):
//   table_new()                                 fresh table with standard handles 1..3
//   open_memory(table, initial: Bytes)          open a memory-backed file stream
//   open_memory_text(table, text)               open a memory-backed stream from text
//   stream_info(table, handle)                  diagnostic snapshot of one slot
//   stream_contents(table, handle)              full backing bytes (open or closed)
//   error_message(table, handle)                stored error text (model indicator)
//   inject_error(table, handle, message)        deterministic fault-injection helper
//   table_stats(table)                          lifetime counters and handle totals
//   verify(table)                               check all model invariants
//
// Public API (qualified as stage1_xrt_io.<name>):
//
//   Constants:
//     MAX_HANDLES = 512                 // matches C X_MAX_FILES
//     STDIN_HANDLE = 1, STDOUT_HANDLE = 2, STDERR_HANDLE = 3
//     FIRST_DYNAMIC_HANDLE = 4
//     MAX_READ_BYTES = 1073741824       // runtime io.read max_bytes cap (1 GiB)
//     MAX_STREAM_BYTES = 1073741824     // modeled backing-store/position cap
//     UNGETC_LIMIT = 16                 // modeled pushback stack bound
//     SEEK_SET = 0, SEEK_CUR = 1, SEEK_END = 2
//     KIND_FILE = 0, KIND_DESCRIPTOR = 1
//     NO_DESCRIPTOR = -1
//     INT64_MAX / INT64_MIN
//
//   Records:
//     Stage1XrtIoStream       one handle-table slot (see fields below)
//     Stage1XrtIoTable        slots plus lifetime counters
//     Stage1XrtIoStreamInfo   diagnostic snapshot returned by stream_info
//     Stage1XrtIoTableStats   snapshot returned by table_stats
//     Stage1XrtIoLine         read_line result { has_line, data: Bytes }
//
//   Runtime primitives (typed Result<_, Stage1XrtError>):
//     stdin() -> integer
//     stdout() -> integer
//     stderr() -> integer
//     read(mutable table, handle, max_bytes) -> Result<Bytes, Stage1XrtError>
//     write(mutable table, handle, data: Bytes) -> Result<integer, Stage1XrtError>
//     seek(mutable table, handle, offset, whence) -> Result<integer, Stage1XrtError>
//     tell(mutable table, handle) -> Result<integer, Stage1XrtError>
//     eof(table, handle) -> boolean
//     error(table, handle) -> boolean
//     clear_error(mutable table, handle) -> Result<unit, Stage1XrtError>
//     ungetc(mutable table, handle, byte_value) -> Result<unit, Stage1XrtError>
//     flush(mutable table, handle) -> Result<unit, Stage1XrtError>
//     close(mutable table, handle) -> Result<unit, Stage1XrtError>
//     is_closed(table, handle) -> boolean
//     read_line(mutable table, handle) -> Result<Stage1XrtIoLine, Stage1XrtError>
//     from_fd(mutable table, fd_value) -> Result<integer, Stage1XrtError>
//     fd(table, handle) -> Result<integer, Stage1XrtError>
//
//   Model helpers:
//     table_new() -> Stage1XrtIoTable
//     open_memory(mutable table, initial: Bytes) -> Result<integer, Stage1XrtError>
//     open_memory_text(mutable table, text) -> Result<integer, Stage1XrtError>
//     stream_info(table, handle) -> Result<Stage1XrtIoStreamInfo, Stage1XrtError>
//     stream_contents(table, handle) -> Result<Bytes, Stage1XrtError>
//     error_message(table, handle) -> Result<string, Stage1XrtError>
//     inject_error(mutable table, handle, message) -> Result<unit, Stage1XrtError>
//     table_stats(table) -> Stage1XrtIoTableStats
//     verify(table) -> Result<unit, Stage1XrtError>
//
// Handle-table model (matches X_MAX_FILES = 512):
//   - A table starts with three standard slots: handle 1 = stdin (descriptor 0),
//     handle 2 = stdout (descriptor 1), handle 3 = stderr (descriptor 2).  They
//     are kind KIND_FILE, owned = false, initially open, empty, and seekable in
//     this memory model (real stdio may be a terminal or otherwise unseekable).
//   - Dynamic slots are appended at the first never-used index starting at
//     handle 4 and are capped at handle 512.  As in the C runtime, close()
//     marks a slot closed but never marks it unused, so closed handles are
//     NEVER reused; the 510th concurrent/dynamic open fails with "too many open
//     handles" even if earlier slots were closed.  The slots list is dense
//     (every list element is a used slot), so handle validity is
//     1 <= handle <= slots.length().
//   - Standard handles are not owned: close() marks them closed but retains
//     their flags and data, mirroring the runtime's non-owned fflush path.
//     Dynamic streams are owned: after close(), eof()/error() report true and
//     clear_error() reports closed-or-invalid, mirroring the runtime's
//     fp = NULL state.  Backing data is kept for diagnostic observation.
//   - Stream kinds: KIND_FILE (0) is a seekable memory-backed file stream
//     supporting ungetc and eof/error indicators.  KIND_DESCRIPTOR (1) is a
//     non-seekable descriptor stand-in created by from_fd(); seek/tell return
//     "handle is not seekable", ungetc returns "handle does not support
//     ungetc", and eof()/error() return false (even after close), matching the
//     runtime's kind != 0 branches.  No real sockets, raw fds, or PTYs exist.
//
// Stream state:
//   - `data` is the backing byte buffer ([integer] values 0..255).  `position`
//     is the underlying cursor into `data` (0..MAX_STREAM_BYTES; it may exceed
//     data.length() after seeking past end, in which case reads see no bytes
//     and writes zero-fill the gap).
//   - `pushback` is a LIFO stack of bytes pushed by ungetc (last element is
//     read first, bounded by UNGETC_LIMIT = 16).  The logical read cursor is
//     max(0, position - pushback.length()): tell() reports it and SEEK_CUR uses
//     it.  Pushed bytes are returned by read/read_line before underlying bytes;
//     reading a pushed byte does not advance `position`.
//   - `eof` and `error`/`error_message` are sticky indicators.  `eof` is set by
//     a read/read_line that reaches the end, cleared by successful seek,
//     ungetc, or clear_error.  `error`/`error_message` are set only by the
//     model-only inject_error() helper and cleared by clear_error().  Invariant:
//     error == (error_message != "").
//   - `closed` marks a closed handle.  `owned` distinguishes dynamic streams
//     (true) from the three standard handles (false).  `descriptor` is 0/1/2
//     for stdio, the caller-provided label for from_fd(), and NO_DESCRIPTOR
//     (-1) for memory-backed file streams (which have no OS fd).
//   - Per-stream counters (reads, read_lines, writes, bytes_read,
//     bytes_written, seeks, tells, ungetcs, flushes, clear_errors,
//     injected_errors) are model diagnostics; table counters are their sums.
//
// Semantics summary (matched from compiler/lib/runtime_source.ml
// x_builtin_io_*; messages below are the runtime text, prefixed with
// "stage1_xrt_io: " in this module):
//   read(handle, max_bytes)
//     max_bytes must be 1..MAX_READ_BYTES and is validated BEFORE the handle
//     check ("io.read: max_bytes must be positive" / "... is too large",
//     which are panics in C).  Closed/invalid handles error
//     "io.read: handle is closed or invalid".  Reads up to max_bytes, draining
//     pushback first then data at position.  Returns fewer bytes only at end;
//     a read that reaches end with fewer than max_bytes sets eof (for
//     KIND_FILE).  A read at end returns an empty Bytes and sets eof.  A read
//     returning exactly max_bytes does not set eof (matching fread).  Bytes may
//     contain NUL and arbitrary 0..255 values.
//   write(handle, data)
//     Closed/invalid handle errors "io.write: handle is closed or invalid".
//     Empty Bytes returns 0 without touching cursor/data/pushback.  Otherwise
//     writes at the logical position, overwriting existing bytes and
//     zero-filling any gap up to the new end, clears pending pushback, and
//     advances position to logical + count.  Returns the byte count.  Writing
//     does NOT clear the EOF indicator (C only clears it on fseek/rewind/
//     ungetc/clearerr).  Requests extending past MAX_STREAM_BYTES error
//     atomically without modifying the stream.
//   seek(handle, offset, whence)
//     Closed/invalid handle errors "io.seek: handle is closed or invalid";
//     non-file kinds error "io.seek: handle is not seekable".  whence 0 =
//     SEEK_SET (base 0), 1 = SEEK_CUR (base logical position), and ANY other
//     value = SEEK_END (base data length), matching the runtime's ternary
//     mapping (so 2, 3, or -1 all mean end).  On success: discards pushback,
//     clears eof, sets position to the target, returns the new position
//     (matching fseek + ftell).  A negative target, signed 64-bit overflow, or
//     target above MAX_STREAM_BYTES returns a deterministic error, leaves
//     position/pushback unchanged, and mirrors the runtime's clearerr on a
//     failed fseek by clearing eof and error/error_message.
//   tell(handle)
//     Closed/invalid -> "io.tell: handle is closed or invalid"; non-file ->
//     "io.tell: handle is not seekable".  Returns the logical cursor
//     max(0, position - pushback.length()).
//   eof(handle) / error(handle)
//     Invalid, out-of-range, or never-used handles return true.  KIND_DESCRIPTOR
//     handles return false (even when closed).  Closed owned KIND_FILE handles
//     return true (fp = NULL model).  Closed standard handles and open file
//     handles return the stored indicator.
//   clear_error(handle)
//     Invalid/unused handles and closed owned KIND_FILE handles error
//     "io.clear_error: handle is closed or invalid".  On KIND_FILE it clears
//     both eof and error/error_message (clearerr semantics); on KIND_DESCRIPTOR
//     it returns ok without changing indicators; closed standard handles
//     succeed (runtime keeps their fp).
//   ungetc(handle, byte)
//     Validates byte 0..255 BEFORE the handle check ("io.ungetc: byte must be
//     0..255").  Closed/invalid -> "io.ungetc: handle is closed or invalid";
//     non-file -> "io.ungetc: handle does not support ungetc".  Pushes byte
//     onto the LIFO pushback stack, clears eof, and errors
//     "io.ungetc: pushback limit reached (16)" when 16 bytes are already
//     pending (the model bound; C guarantees at least one pushback).
//   flush(handle)
//     Closed/invalid -> "io.flush: handle is closed or invalid".  Successful
//     no-op for both kinds: the model writes directly to the backing buffer, so
//     there is no buffered output to drain; flags and pushback are unchanged.
//   close(handle)
//     handle outside 1..MAX_HANDLES -> "io.close: invalid handle"; unused or
//     already-closed handle -> "io.close: handle is already closed".  Marks the
//     slot closed, clears pushback, keeps backing data for observation, and
//     increments streams_closed.  Slots are never reused.
//   is_closed(handle)
//     Out-of-range, never-used, and closed handles return true; open handles
//     return false.
//   read_line(handle)
//     Closed/invalid -> "io.read_line: handle is closed or invalid".  Reads
//     bytes (pushback first, then data) up to '\n' or end.  Returns
//     Result.ok(Stage1XrtIoLine) with has_line = false only when end-of-stream
//     is reached with no bytes and no newline; otherwise has_line = true.  The
//     newline is not included; a single trailing '\r' is stripped only when a
//     newline was seen (CRLF handling, matching the runtime).  Reaching end
//     sets eof for KIND_FILE.  At EOF with a final unterminated line, that line
//     is returned with has_line = true and the next call returns has_line =
//     false.  No read-fault branch is simulated (Result.error is only for
//     closed/invalid handles).
//   from_fd(fd)
//     fd < 0 -> "io.from_fd: invalid descriptor <fd>"; full table ->
//     "io.from_fd: too many open handles".  Appends a new KIND_DESCRIPTOR
//     handle wrapping the descriptor label, owned and open.  No OS dup is
//     performed; descriptors are opaque non-negative labels in this model.
//   fd(handle)
//     Closed/invalid -> "io.fd: handle is closed or invalid".  Returns 0/1/2
//     for stdio, the stored label for from_fd() handles, and errors
//     "io.fd: handle has no descriptor" for memory-backed file streams
//     (NO_DESCRIPTOR).
//
// Modeled invariants (checked by verify):
//   - 3 <= slots.length() <= MAX_HANDLES; slots 0..2 are standard
//     (owned = false, kind = KIND_FILE, descriptor = index 0/1/2); slots >= 3
//     are owned = true.
//   - kind is KIND_FILE or KIND_DESCRIPTOR.  KIND_FILE dynamic streams have
//     descriptor = NO_DESCRIPTOR; KIND_DESCRIPTOR streams have descriptor >= 0.
//   - data length and position are in 0..MAX_STREAM_BYTES; data bytes and
//     pushback bytes are 0..255; pushback length <= UNGETC_LIMIT.
//   - error == (error_message != "").  KIND_DESCRIPTOR streams have empty
//     pushback, eof = false, error = false, error_message = "".
//   - All counters are non-negative.  Table streams_opened equals
//     slots.length() - 3; streams_closed equals the scanned closed-slot count;
//     every other table counter equals the sum over slots of the matching
//     per-stream counter.
//
// Explicit deviations and honest limits:
//   - Simulation only; wired into the pure-X runtime assembly (Round 3), not to the compiler/runtime.  No real OS files,
//     terminals, sockets, pipes, PTYs, or descriptors are touched; handles
//     cannot be passed to native code or `_runtime_io_*`.  Backing X lists
//     consume far more host memory than the modeled byte counts.
//   - Standard handles are modeled as ordinary empty memory file streams:
//     seek/tell/read/write/ungetc all work on them.  Real stdio handles may be
//     terminals (non-seekable, write-only or read-only, externally driven).
//   - KIND_DESCRIPTOR streams are non-seekable memory-backed stand-ins.  They
//     share the same read/write cursor model as files (no separate inbound /
//     outbound socket buffers), from_fd does not duplicate or validate an OS
//     descriptor (any integer >= 0 is accepted as an opaque label), and fd()
//     on memory-backed file streams has no descriptor whereas the runtime
//     returns the OS fileno (>= 3 for opened files).
//   - The error indicator is sticky status only: read/write/read_line do not
//     fail while it is set, and only the model-only inject_error() sets it.
//     No I/O faults are simulated, so read_line has no read-error branch.  In
//     the C runtime, failed io.read/io.write calls clearerr after recording an
//     error; here failed calls return Result.error and leave flags untouched
//     (except failed seek, which mirrors the runtime's clearerr-on-fseek-fail).
//   - ungetc pushback is bounded at UNGETC_LIMIT = 16; C only guarantees one
//     pushback and libc limits vary.  After ungetc, C leaves the file position
//     indicator unspecified until pushed bytes are consumed; this model defines
//     tell() as max(0, position - pushback.length()), clamping to 0 when
//     pushback extends before the stream start.
//   - Writing while pushback is pending is unspecified in C stdio; this model
//     defines it as clearing pushback and writing at the logical position.
//     flush() is a no-op because writes are unbuffered.  close() retains the
//     backing data for diagnostics instead of freeing it.
//   - MAX_STREAM_BYTES = 1 GiB is a prototype safety cap on positions and
//     backing-store length, not a runtime limit; C fseek/fwrite use platform
//     long/file-size limits and OS errors.  Extending a stream materializes
//     zero bytes in a list (no sparse files); large extensions are expensive.
//   - read_line returns a typed Result<Stage1XrtIoLine, Stage1XrtError> instead
//     of the runtime's mixed (status, has_line, Bytes|string) tuple, so the
//     error-message-as-payload branch is represented as Result.error instead.
//   - Model counters, stream_info, stream_contents, inject_error, and verify
//     are diagnostic additions, not runtime behavior.  Direct record mutation
//     can violate invariants; verify detects it but does not prevent it.
//   - Table allocation scans/append and handle checks are single-threaded and
//     O(1); verify is O(slots + bytes) and intended for tests/debugging, not
//     the hot path.  Host memory exhaustion of the backing lists is not
//     recoverable.

module stage1_xrt_io

import bytes
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_IO_MAX_HANDLES = 512
constant STAGE1_XRT_IO_STDIN_HANDLE = 1
constant STAGE1_XRT_IO_STDOUT_HANDLE = 2
constant STAGE1_XRT_IO_STDERR_HANDLE = 3
constant STAGE1_XRT_IO_FIRST_DYNAMIC_HANDLE = 4
constant STAGE1_XRT_IO_MAX_READ_BYTES = 1073741824
constant STAGE1_XRT_IO_MAX_STREAM_BYTES = 1073741824
constant STAGE1_XRT_IO_UNGETC_LIMIT = 16
constant STAGE1_XRT_IO_SEEK_SET = 0
constant STAGE1_XRT_IO_SEEK_CUR = 1
constant STAGE1_XRT_IO_SEEK_END = 2
constant STAGE1_XRT_IO_KIND_FILE = 0
constant STAGE1_XRT_IO_KIND_DESCRIPTOR = 1
constant STAGE1_XRT_IO_NO_DESCRIPTOR = -1
constant STAGE1_XRT_IO_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_IO_INT64_MIN = -9223372036854775807 - 1

// ---------------------------------------------------------------- types

// One handle-table slot.  Fields are maintained by this module's API; treat
// them as read-only observers and mutate only through the public functions.
record Stage1XrtIoStream {
    kind: integer,
    owned: boolean,
    closed: boolean,
    data: [integer],
    position: integer,
    pushback: [integer],
    eof: boolean,
    error: boolean,
    error_message: string,
    descriptor: integer,
    reads: integer,
    read_lines: integer,
    writes: integer,
    bytes_read: integer,
    bytes_written: integer,
    seeks: integer,
    tells: integer,
    ungetcs: integer,
    flushes: integer,
    clear_errors: integer,
    injected_errors: integer,
}

// Handle table: dense list of used slots (handle = index + 1) plus lifetime
// counters.  slots 0..2 are the standard handles; slots >= 3 are dynamic.
record Stage1XrtIoTable {
    slots: [Stage1XrtIoStream],
    streams_opened: integer,
    streams_closed: integer,
    reads: integer,
    read_lines: integer,
    writes: integer,
    bytes_read: integer,
    bytes_written: integer,
    seeks: integer,
    tells: integer,
    ungetcs: integer,
    flushes: integer,
    clear_errors: integer,
    injected_errors: integer,
}

// Diagnostic snapshot of one slot (raw stored indicators; use eof()/error() for
// the runtime observer semantics that also consider kind/closed/owned).
record Stage1XrtIoStreamInfo {
    handle: integer,
    kind: integer,
    owned: boolean,
    standard: boolean,
    closed: boolean,
    position: integer,
    logical_position: integer,
    data_length: integer,
    pushback_count: integer,
    eof: boolean,
    error: boolean,
    error_message: string,
    descriptor: integer,
    reads: integer,
    read_lines: integer,
    writes: integer,
    bytes_read: integer,
    bytes_written: integer,
    seeks: integer,
    tells: integer,
    ungetcs: integer,
    flushes: integer,
    clear_errors: integer,
    injected_errors: integer,
}

record Stage1XrtIoTableStats {
    handles_used: integer,
    handles_open: integer,
    handles_closed: integer,
    handles_available: integer,
    streams_opened: integer,
    streams_closed: integer,
    reads: integer,
    read_lines: integer,
    writes: integer,
    bytes_read: integer,
    bytes_written: integer,
    seeks: integer,
    tells: integer,
    ungetcs: integer,
    flushes: integer,
    clear_errors: integer,
    injected_errors: integer,
}

// Typed read_line result: has_line is false only at end-of-stream with no
// bytes and no newline; data excludes the newline and a trailing CR before a
// newline.
record Stage1XrtIoLine {
    has_line: boolean,
    data: Bytes,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_io_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_io: " + message)
}

// True when handle names a used slot in the table (closed or open).  Never-used
// handles (beyond slots.length()) and out-of-range handles are invalid.
function stage1_xrt_io_internal_valid_used(table: Stage1XrtIoTable, handle: integer) -> boolean {
    if handle < 1 or handle > STAGE1_XRT_IO_MAX_HANDLES then {
        return false
    }
    if handle > table.slots.length() then {
        return false
    }
    return true
}

// Resolves an open handle to its slot index, or returns the runtime-shaped
// closed-or-invalid error for the operation.
function stage1_xrt_io_internal_require_open(table: Stage1XrtIoTable, handle: integer, operation: string) -> Result<integer, Stage1XrtError> {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            operation + ": handle is closed or invalid"))
    }
    let index = handle - 1
    if table.slots[index].closed then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            operation + ": handle is closed or invalid"))
    }
    return Result.ok(value: index)
}

// Logical cursor: underlying position minus pending pushback, clamped at 0.
function stage1_xrt_io_internal_logical_position(stream: Stage1XrtIoStream) -> integer {
    let value = stream.position - stream.pushback.length()
    if value < 0 then {
        return 0
    }
    return value
}

// Copies Bytes (0..255) into a fresh [integer] list.
function stage1_xrt_io_internal_bytes_to_list(data: Bytes) -> [integer] {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(stage1_xrt.byte_at(data, index) & 255)
        index += 1
    }
    return out
}

// Builds a fresh Bytes from a [integer] byte list (masked to 0..255).
function stage1_xrt_io_internal_list_to_bytes(values: [integer]) -> Bytes {
    let count = values.length()
    let out = bytes.new(count)
    let mutable index = 0
    while index < count {
        bytes.append(out, values[index] & 255)
        index += 1
    }
    return out
}

function stage1_xrt_io_internal_new_stream(kind: integer, owned: boolean, descriptor: integer, data: [integer]) -> Stage1XrtIoStream {
    return Stage1XrtIoStream(
        kind: kind,
        owned: owned,
        closed: false,
        data: data,
        position: 0,
        pushback: [],
        eof: false,
        error: false,
        error_message: "",
        descriptor: descriptor,
        reads: 0,
        read_lines: 0,
        writes: 0,
        bytes_read: 0,
        bytes_written: 0,
        seeks: 0,
        tells: 0,
        ungetcs: 0,
        flushes: 0,
        clear_errors: 0,
        injected_errors: 0)
}

// ---------------------------------------------------------------- table lifecycle

// Fresh table with standard handles 1..3 (stdin/stdout/stderr), open and empty.
function stage1_xrt_io_table_new() -> Stage1XrtIoTable {
    let mutable slots: [Stage1XrtIoStream] = []
    let mutable empty_stdin: [integer] = []
    let mutable empty_stdout: [integer] = []
    let mutable empty_stderr: [integer] = []
    slots.push(stage1_xrt_io_internal_new_stream(
        STAGE1_XRT_IO_KIND_FILE, false, 0, empty_stdin))
    slots.push(stage1_xrt_io_internal_new_stream(
        STAGE1_XRT_IO_KIND_FILE, false, 1, empty_stdout))
    slots.push(stage1_xrt_io_internal_new_stream(
        STAGE1_XRT_IO_KIND_FILE, false, 2, empty_stderr))
    return Stage1XrtIoTable(
        slots: slots,
        streams_opened: 0,
        streams_closed: 0,
        reads: 0,
        read_lines: 0,
        writes: 0,
        bytes_read: 0,
        bytes_written: 0,
        seeks: 0,
        tells: 0,
        ungetcs: 0,
        flushes: 0,
        clear_errors: 0,
        injected_errors: 0)
}

// Opens a memory-backed file stream initialized with a copy of initial.
// Allocates the next never-used dynamic handle (4..512); closed handles are
// not reused, matching the C runtime's slot allocation.
function stage1_xrt_io_open_memory(mutable table: Stage1XrtIoTable, initial: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(initial)
    if count > STAGE1_XRT_IO_MAX_STREAM_BYTES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "open_memory: initial data " + string(count) + " bytes exceeds maximum "
                + string(STAGE1_XRT_IO_MAX_STREAM_BYTES)))
    }
    if table.slots.length() >= STAGE1_XRT_IO_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "open_memory: too many open handles"))
    }
    let stream = stage1_xrt_io_internal_new_stream(
        STAGE1_XRT_IO_KIND_FILE,
        true,
        STAGE1_XRT_IO_NO_DESCRIPTOR,
        stage1_xrt_io_internal_bytes_to_list(initial))
    table.slots.push(stream)
    table.streams_opened += 1
    return Result.ok(value: table.slots.length())
}

// Convenience wrapper over open_memory for UTF-8 text (encoded as UTF-8 bytes).
function stage1_xrt_io_open_memory_text(mutable table: Stage1XrtIoTable, text: string) -> Result<integer, Stage1XrtError> {
    let data = stage1_xrt.string_to_bytes(text)
    return stage1_xrt_io_open_memory(table, data)
}

// ---------------------------------------------------------------- runtime primitives

function stage1_xrt_io_stdin() -> integer {
    return STAGE1_XRT_IO_STDIN_HANDLE
}

function stage1_xrt_io_stdout() -> integer {
    return STAGE1_XRT_IO_STDOUT_HANDLE
}

function stage1_xrt_io_stderr() -> integer {
    return STAGE1_XRT_IO_STDERR_HANDLE
}

// Reads up to max_bytes from handle.  max_bytes must be 1..MAX_READ_BYTES
// (validated before the handle check, matching the runtime panic order).
// Drains pushback first, then data at position.  Sets eof when fewer than
// max_bytes are available for KIND_FILE; a read returning exactly max_bytes
// leaves eof unchanged.
function stage1_xrt_io_read(mutable table: Stage1XrtIoTable, handle: integer, max_bytes: integer) -> Result<Bytes, Stage1XrtError> {
    if max_bytes <= 0 then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.read: max_bytes must be positive"))
    }
    if max_bytes > STAGE1_XRT_IO_MAX_READ_BYTES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.read: max_bytes is too large"))
    }
    when stage1_xrt_io_internal_require_open(table, handle, "io.read") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            let pending = stream.pushback.length()
            let mutable remaining_data = 0
            if stream.position < stream.data.length() then {
                remaining_data = stream.data.length() - stream.position
            }
            let available = pending + remaining_data
            let mutable take = max_bytes
            if take > available then {
                take = available
            }
            let out = bytes.new(take)
            let mutable remaining = take
            while remaining > 0 and stream.pushback.length() > 0 {
                bytes.append(out, stream.pushback.pop() & 255)
                remaining -= 1
            }
            while remaining > 0 {
                bytes.append(out, stream.data[stream.position] & 255)
                stream.position += 1
                remaining -= 1
            }
            if stream.kind == STAGE1_XRT_IO_KIND_FILE and take < max_bytes then {
                stream.eof = true
            }
            stream.reads += 1
            stream.bytes_read += take
            table.slots[index] = stream
            table.reads += 1
            table.bytes_read += take
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.read failed"))
}

// Writes data at the logical position (clearing pending pushback, overwriting
// existing bytes, zero-filling any gap) and advances position.  Empty Bytes is
// a successful no-op returning 0.  Writing does not clear eof.
function stage1_xrt_io_write(mutable table: Stage1XrtIoTable, handle: integer, data: Bytes) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.write") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            let count = bytes.length(data)
            if count == 0 then {
                stream.writes += 1
                table.slots[index] = stream
                table.writes += 1
                return Result.ok(value: 0)
            }
            let logical = stage1_xrt_io_internal_logical_position(stream)
            if count > STAGE1_XRT_IO_MAX_STREAM_BYTES - logical then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "io.write: " + string(count) + " bytes at position " + string(logical)
                        + " exceed maximum stream size "
                        + string(STAGE1_XRT_IO_MAX_STREAM_BYTES)))
            }
            let end_pos = logical + count
            stream.pushback = []
            while stream.data.length() < end_pos {
                stream.data.push(0)
            }
            let mutable byte_index = 0
            while byte_index < count {
                stream.data[logical + byte_index] = stage1_xrt.byte_at(data, byte_index) & 255
                byte_index += 1
            }
            stream.position = end_pos
            stream.writes += 1
            stream.bytes_written += count
            table.slots[index] = stream
            table.writes += 1
            table.bytes_written += count
            return Result.ok(value: count)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.write failed"))
}

// Seeks a KIND_FILE handle.  whence 0 = SET, 1 = CUR (logical position), any
// other value = END (data length), matching the runtime ternary.  Success
// discards pushback, clears eof, and returns the new position.  Failure
// (negative target, overflow, above MAX_STREAM_BYTES) clears eof and
// error/error_message to mirror the runtime's clearerr on failed fseek.
function stage1_xrt_io_seek(mutable table: Stage1XrtIoTable, handle: integer, offset: integer, whence: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.seek") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "io.seek: handle is not seekable"))
            }
            let mutable base = 0
            if whence == STAGE1_XRT_IO_SEEK_CUR then {
                base = stage1_xrt_io_internal_logical_position(stream)
            } else if whence != STAGE1_XRT_IO_SEEK_SET then {
                base = stream.data.length()
            }
            let mutable target = 0
            let mutable overflow = false
            if offset > 0 and base > STAGE1_XRT_IO_INT64_MAX - offset then {
                overflow = true
            } else if offset < 0 and base < STAGE1_XRT_IO_INT64_MIN - offset then {
                overflow = true
            } else {
                target = base + offset
            }
            let mutable failure = ""
            if overflow then {
                failure = "io.seek: offset out of range"
            } else if target < 0 then {
                failure = "io.seek: invalid seek position " + string(target)
            } else if target > STAGE1_XRT_IO_MAX_STREAM_BYTES then {
                failure = "io.seek: position " + string(target) + " exceeds maximum " +
                    string(STAGE1_XRT_IO_MAX_STREAM_BYTES)
            }
            if failure != "" then {
                stream.eof = false
                stream.error = false
                stream.error_message = ""
                table.slots[index] = stream
                return Result.error(problem: stage1_xrt_io_internal_error(failure))
            }
            stream.pushback = []
            stream.position = target
            stream.eof = false
            stream.seeks += 1
            table.slots[index] = stream
            table.seeks += 1
            return Result.ok(value: target)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.seek failed"))
}

// Returns the logical cursor max(0, position - pushback.length()) for KIND_FILE.
function stage1_xrt_io_tell(mutable table: Stage1XrtIoTable, handle: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.tell") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "io.tell: handle is not seekable"))
            }
            let position = stage1_xrt_io_internal_logical_position(stream)
            stream.tells += 1
            table.slots[index] = stream
            table.tells += 1
            return Result.ok(value: position)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.tell failed"))
}

// Runtime-shaped EOF observer: invalid/unused -> true; non-file -> false;
// closed owned file -> true; otherwise the stored eof indicator.
function stage1_xrt_io_eof(table: Stage1XrtIoTable, handle: integer) -> boolean {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return true
    }
    let stream = table.slots[handle - 1]
    if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
        return false
    }
    if stream.closed and stream.owned then {
        return true
    }
    return stream.eof
}

// Runtime-shaped error observer: invalid/unused -> true; non-file -> false;
// closed owned file -> true; otherwise the stored error indicator.
function stage1_xrt_io_error(table: Stage1XrtIoTable, handle: integer) -> boolean {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return true
    }
    let stream = table.slots[handle - 1]
    if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
        return false
    }
    if stream.closed and stream.owned then {
        return true
    }
    return stream.error
}

// Clears the stored error indicator (and eof, matching clearerr).  Invalid or
// unused handles and closed owned files error; closed standard handles and
// KIND_DESCRIPTOR handles succeed (runtime only checks fp for kind 0).
function stage1_xrt_io_clear_error(mutable table: Stage1XrtIoTable, handle: integer) -> Result<unit, Stage1XrtError> {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.clear_error: handle is closed or invalid"))
    }
    let index = handle - 1
    let mutable stream = table.slots[index]
    if stream.kind == STAGE1_XRT_IO_KIND_FILE and stream.closed and stream.owned then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.clear_error: handle is closed or invalid"))
    }
    if stream.kind == STAGE1_XRT_IO_KIND_FILE then {
        stream.eof = false
        stream.error = false
        stream.error_message = ""
    }
    stream.clear_errors += 1
    table.slots[index] = stream
    table.clear_errors += 1
    return Result.ok(value: ())
}

// Pushes one byte (0..255) onto the LIFO pushback stack for a KIND_FILE handle
// and clears eof.  Byte range is validated before the handle check.  Bounded by
// UNGETC_LIMIT (16), a model choice (C guarantees at least one pushback).
function stage1_xrt_io_ungetc(mutable table: Stage1XrtIoTable, handle: integer, byte_value: integer) -> Result<unit, Stage1XrtError> {
    if byte_value < 0 or byte_value > 255 then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.ungetc: byte must be 0..255"))
    }
    when stage1_xrt_io_internal_require_open(table, handle, "io.ungetc") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "io.ungetc: handle does not support ungetc"))
            }
            if stream.pushback.length() >= STAGE1_XRT_IO_UNGETC_LIMIT then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "io.ungetc: pushback limit reached ("
                        + string(STAGE1_XRT_IO_UNGETC_LIMIT) + ")"))
            }
            stream.pushback.push(byte_value & 255)
            stream.eof = false
            stream.ungetcs += 1
            table.slots[index] = stream
            table.ungetcs += 1
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.ungetc failed"))
}

// Successful no-op for both kinds: the model writes directly to the backing
// buffer, so there is no buffered output to drain.  Flags and pushback remain.
function stage1_xrt_io_flush(mutable table: Stage1XrtIoTable, handle: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.flush") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            stream.flushes += 1
            table.slots[index] = stream
            table.flushes += 1
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.flush failed"))
}

// Closes a handle: out-of-range -> "io.close: invalid handle"; unused or
// already closed -> "io.close: handle is already closed".  Marks closed,
// discards pushback, keeps backing data for diagnostics.  Slots are never
// reused.
function stage1_xrt_io_close(mutable table: Stage1XrtIoTable, handle: integer) -> Result<unit, Stage1XrtError> {
    if handle < 1 or handle > STAGE1_XRT_IO_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.close: invalid handle"))
    }
    if handle > table.slots.length() then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.close: handle is already closed"))
    }
    let index = handle - 1
    let mutable stream = table.slots[index]
    if stream.closed then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.close: handle is already closed"))
    }
    stream.closed = true
    stream.pushback = []
    table.slots[index] = stream
    table.streams_closed += 1
    return Result.ok(value: ())
}

// Out-of-range, never-used, and closed handles are closed; open handles are
// not.
function stage1_xrt_io_is_closed(table: Stage1XrtIoTable, handle: integer) -> boolean {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return true
    }
    return table.slots[handle - 1].closed
}

// Reads one line without the trailing newline.  Strips one trailing CR only
// when a newline was seen (CRLF).  has_line is false only at EOF with no bytes
// and no newline.  Sets eof on end-of-stream for KIND_FILE.
function stage1_xrt_io_read_line(mutable table: Stage1XrtIoTable, handle: integer) -> Result<Stage1XrtIoLine, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.read_line") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            let mutable line: [integer] = []
            let mutable saw_newline = false
            let mutable at_eof = false
            let mutable done = false
            while not done {
                let mutable byte_value = 0
                let mutable got = false
                if stream.pushback.length() > 0 then {
                    byte_value = stream.pushback.pop() & 255
                    got = true
                } else if stream.position < stream.data.length() then {
                    byte_value = stream.data[stream.position] & 255
                    stream.position += 1
                    got = true
                }
                if not got then {
                    at_eof = true
                    done = true
                } else if byte_value == 10 then {
                    saw_newline = true
                    done = true
                } else {
                    line.push(byte_value)
                }
            }
            if stream.kind == STAGE1_XRT_IO_KIND_FILE and at_eof then {
                stream.eof = true
            }
            let has_line = not (at_eof and line.length() == 0 and not saw_newline)
            if saw_newline and line.length() > 0 and line[line.length() - 1] == 13 then {
                line.pop()
            }
            let out = stage1_xrt_io_internal_list_to_bytes(line)
            stream.read_lines += 1
            table.slots[index] = stream
            table.read_lines += 1
            return Result.ok(value: Stage1XrtIoLine(has_line: has_line, data: out))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.read_line failed"))
}

// Wraps a non-negative descriptor label in a new KIND_DESCRIPTOR handle.  No
// OS dup is performed.  Errors on negative descriptors or a full table.
function stage1_xrt_io_from_fd(mutable table: Stage1XrtIoTable, fd_value: integer) -> Result<integer, Stage1XrtError> {
    if fd_value < 0 then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.from_fd: invalid descriptor " + string(fd_value)))
    }
    if table.slots.length() >= STAGE1_XRT_IO_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "io.from_fd: too many open handles"))
    }
    let mutable empty: [integer] = []
    let stream = stage1_xrt_io_internal_new_stream(
        STAGE1_XRT_IO_KIND_DESCRIPTOR, true, fd_value, empty)
    table.slots.push(stream)
    table.streams_opened += 1
    return Result.ok(value: table.slots.length())
}

// Returns the modeled descriptor: 0/1/2 for stdio, the label for from_fd
// handles, or an error for memory-backed file streams (NO_DESCRIPTOR).
function stage1_xrt_io_fd(table: Stage1XrtIoTable, handle: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "io.fd") is {
        Result.ok(value: index) => {
            let stream = table.slots[index]
            if stream.descriptor >= 0 then {
                return Result.ok(value: stream.descriptor)
            }
            return Result.error(problem: stage1_xrt_io_internal_error(
                "io.fd: handle has no descriptor"))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("io.fd failed"))
}

// ---------------------------------------------------------------- model observers and helpers

function stage1_xrt_io_stream_info(table: Stage1XrtIoTable, handle: integer) -> Result<Stage1XrtIoStreamInfo, Stage1XrtError> {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "stream_info: handle is invalid or unused"))
    }
    let index = handle - 1
    let stream = table.slots[index]
    return Result.ok(value: Stage1XrtIoStreamInfo(
        handle: handle,
        kind: stream.kind,
        owned: stream.owned,
        standard: index < 3,
        closed: stream.closed,
        position: stream.position,
        logical_position: stage1_xrt_io_internal_logical_position(stream),
        data_length: stream.data.length(),
        pushback_count: stream.pushback.length(),
        eof: stream.eof,
        error: stream.error,
        error_message: stream.error_message,
        descriptor: stream.descriptor,
        reads: stream.reads,
        read_lines: stream.read_lines,
        writes: stream.writes,
        bytes_read: stream.bytes_read,
        bytes_written: stream.bytes_written,
        seeks: stream.seeks,
        tells: stream.tells,
        ungetcs: stream.ungetcs,
        flushes: stream.flushes,
        clear_errors: stream.clear_errors,
        injected_errors: stream.injected_errors))
}

// Full backing bytes of a used slot (open or closed); diagnostic helper.
function stage1_xrt_io_stream_contents(table: Stage1XrtIoTable, handle: integer) -> Result<Bytes, Stage1XrtError> {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "stream_contents: handle is invalid or unused"))
    }
    let stream = table.slots[handle - 1]
    return Result.ok(value: stage1_xrt_io_internal_list_to_bytes(stream.data))
}

// Stored error text of a used slot (empty when no injected error).
function stage1_xrt_io_error_message(table: Stage1XrtIoTable, handle: integer) -> Result<string, Stage1XrtError> {
    if not stage1_xrt_io_internal_valid_used(table, handle) then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "error_message: handle is invalid or unused"))
    }
    return Result.ok(value: table.slots[handle - 1].error_message)
}

// Model-only fault injection: sets the sticky error flag and message on an
// open KIND_FILE stream.  Reads/writes continue to work while it is set; clear
// it with clear_error().
function stage1_xrt_io_inject_error(mutable table: Stage1XrtIoTable, handle: integer, message: string) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_io_internal_require_open(table, handle, "inject_error") is {
        Result.ok(value: index) => {
            let mutable stream = table.slots[index]
            if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "inject_error: handle does not support error state"))
            }
            if message == "" then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "inject_error: message must not be empty"))
            }
            stream.error = true
            stream.error_message = message
            stream.injected_errors += 1
            table.slots[index] = stream
            table.injected_errors += 1
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_io_internal_error("inject_error failed"))
}

function stage1_xrt_io_table_stats(table: Stage1XrtIoTable) -> Stage1XrtIoTableStats {
    let count = table.slots.length()
    let mutable open_count = 0
    let mutable closed_count = 0
    let mutable index = 0
    while index < count {
        if table.slots[index].closed then {
            closed_count += 1
        } else {
            open_count += 1
        }
        index += 1
    }
    let mutable available = STAGE1_XRT_IO_MAX_HANDLES - count
    if available < 0 then {
        available = 0
    }
    return Stage1XrtIoTableStats(
        handles_used: count,
        handles_open: open_count,
        handles_closed: closed_count,
        handles_available: available,
        streams_opened: table.streams_opened,
        streams_closed: table.streams_closed,
        reads: table.reads,
        read_lines: table.read_lines,
        writes: table.writes,
        bytes_read: table.bytes_read,
        bytes_written: table.bytes_written,
        seeks: table.seeks,
        tells: table.tells,
        ungetcs: table.ungetcs,
        flushes: table.flushes,
        clear_errors: table.clear_errors,
        injected_errors: table.injected_errors)
}

// Checks the model invariants listed in the module header.  O(slots + bytes);
// intended for tests/debugging, not the operation fast path.
function stage1_xrt_io_verify(table: Stage1XrtIoTable) -> Result<unit, Stage1XrtError> {
    let count = table.slots.length()
    if count < 3 then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: table has " + string(count) + " slots (expected at least 3 standard handles)"))
    }
    if count > STAGE1_XRT_IO_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: table has " + string(count) + " slots (maximum "
                + string(STAGE1_XRT_IO_MAX_HANDLES) + ")"))
    }
    let mutable open_count = 0
    let mutable closed_count = 0
    let mutable sum_reads = 0
    let mutable sum_read_lines = 0
    let mutable sum_writes = 0
    let mutable sum_bytes_read = 0
    let mutable sum_bytes_written = 0
    let mutable sum_seeks = 0
    let mutable sum_tells = 0
    let mutable sum_ungetcs = 0
    let mutable sum_flushes = 0
    let mutable sum_clear_errors = 0
    let mutable sum_injected_errors = 0
    let mutable index = 0
    while index < count {
        let stream = table.slots[index]
        let handle = index + 1
        let label = "slot " + string(index) + " (handle " + string(handle) + ")"
        if index < 3 then {
            if stream.owned then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " is a standard handle but is owned"))
            }
            if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " is a standard handle with kind "
                        + string(stream.kind)))
            }
            if stream.descriptor != index then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " standard descriptor " + string(stream.descriptor)
                        + " does not match " + string(index)))
            }
        } else {
            if not stream.owned then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " is a dynamic handle but is not owned"))
            }
            if stream.kind == STAGE1_XRT_IO_KIND_FILE then {
                if stream.descriptor != STAGE1_XRT_IO_NO_DESCRIPTOR then {
                    return Result.error(problem: stage1_xrt_io_internal_error(
                        "verify: " + label + " file stream has descriptor "
                            + string(stream.descriptor)))
                }
            } else if stream.kind == STAGE1_XRT_IO_KIND_DESCRIPTOR then {
                if stream.descriptor < 0 then {
                    return Result.error(problem: stage1_xrt_io_internal_error(
                        "verify: " + label + " descriptor stream has negative descriptor "
                            + string(stream.descriptor)))
                }
            } else {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " has invalid kind " + string(stream.kind)))
            }
        }
        if stream.data.length() > STAGE1_XRT_IO_MAX_STREAM_BYTES then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " data length " + string(stream.data.length())
                    + " exceeds " + string(STAGE1_XRT_IO_MAX_STREAM_BYTES)))
        }
        if stream.position < 0 or stream.position > STAGE1_XRT_IO_MAX_STREAM_BYTES then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " position " + string(stream.position)
                    + " is out of range 0.." + string(STAGE1_XRT_IO_MAX_STREAM_BYTES)))
        }
        if stream.pushback.length() > STAGE1_XRT_IO_UNGETC_LIMIT then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " pushback length " + string(stream.pushback.length())
                    + " exceeds " + string(STAGE1_XRT_IO_UNGETC_LIMIT)))
        }
        let mutable data_index = 0
        while data_index < stream.data.length() {
            let value = stream.data[data_index]
            if value < 0 or value > 255 then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " data byte " + string(data_index)
                        + " has value " + string(value) + " outside 0..255"))
            }
            data_index += 1
        }
        let mutable push_index = 0
        while push_index < stream.pushback.length() {
            let value = stream.pushback[push_index]
            if value < 0 or value > 255 then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " pushback byte " + string(push_index)
                        + " has value " + string(value) + " outside 0..255"))
            }
            push_index += 1
        }
        if stream.error and stream.error_message == "" then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " error flag is set with an empty message"))
        }
        if not stream.error and stream.error_message != "" then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " error flag is clear but message is not empty"))
        }
        if stream.kind != STAGE1_XRT_IO_KIND_FILE then {
            if stream.pushback.length() != 0 then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " descriptor stream has pending pushback"))
            }
            if stream.eof then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " descriptor stream has eof set"))
            }
            if stream.error then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " descriptor stream has error set"))
            }
            if stream.error_message != "" then {
                return Result.error(problem: stage1_xrt_io_internal_error(
                    "verify: " + label + " descriptor stream has error_message set"))
            }
        }
        if stream.reads < 0 or stream.read_lines < 0 or stream.writes < 0 then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " has a negative operation counter"))
        }
        if stream.bytes_read < 0 or stream.bytes_written < 0 then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " has a negative byte counter"))
        }
        if stream.seeks < 0 or stream.tells < 0 or stream.ungetcs < 0 then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " has a negative operation counter"))
        }
        if stream.flushes < 0 or stream.clear_errors < 0 or stream.injected_errors < 0 then {
            return Result.error(problem: stage1_xrt_io_internal_error(
                "verify: " + label + " has a negative operation counter"))
        }
        if stream.closed then {
            closed_count += 1
        } else {
            open_count += 1
        }
        sum_reads += stream.reads
        sum_read_lines += stream.read_lines
        sum_writes += stream.writes
        sum_bytes_read += stream.bytes_read
        sum_bytes_written += stream.bytes_written
        sum_seeks += stream.seeks
        sum_tells += stream.tells
        sum_ungetcs += stream.ungetcs
        sum_flushes += stream.flushes
        sum_clear_errors += stream.clear_errors
        sum_injected_errors += stream.injected_errors
        index += 1
    }
    if table.streams_opened != count - 3 then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: streams_opened " + string(table.streams_opened)
                + " does not match dynamic slots " + string(count - 3)))
    }
    if table.streams_closed != closed_count then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: streams_closed " + string(table.streams_closed)
                + " does not match closed slots " + string(closed_count)))
    }
    if table.reads != sum_reads then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: reads " + string(table.reads) + " does not match " + string(sum_reads)))
    }
    if table.read_lines != sum_read_lines then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: read_lines " + string(table.read_lines)
                + " does not match " + string(sum_read_lines)))
    }
    if table.writes != sum_writes then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: writes " + string(table.writes) + " does not match " + string(sum_writes)))
    }
    if table.bytes_read != sum_bytes_read then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: bytes_read " + string(table.bytes_read)
                + " does not match " + string(sum_bytes_read)))
    }
    if table.bytes_written != sum_bytes_written then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: bytes_written " + string(table.bytes_written)
                + " does not match " + string(sum_bytes_written)))
    }
    if table.seeks != sum_seeks then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: seeks " + string(table.seeks) + " does not match " + string(sum_seeks)))
    }
    if table.tells != sum_tells then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: tells " + string(table.tells) + " does not match " + string(sum_tells)))
    }
    if table.ungetcs != sum_ungetcs then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: ungetcs " + string(table.ungetcs)
                + " does not match " + string(sum_ungetcs)))
    }
    if table.flushes != sum_flushes then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: flushes " + string(table.flushes)
                + " does not match " + string(sum_flushes)))
    }
    if table.clear_errors != sum_clear_errors then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: clear_errors " + string(table.clear_errors)
                + " does not match " + string(sum_clear_errors)))
    }
    if table.injected_errors != sum_injected_errors then {
        return Result.error(problem: stage1_xrt_io_internal_error(
            "verify: injected_errors " + string(table.injected_errors)
                + " does not match " + string(sum_injected_errors)))
    }
    return Result.ok(value: ())
}
