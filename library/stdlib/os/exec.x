module std.os.exec

import std.platform.c
import std.errors
import std.strings
import std.strconv
import std.io

// Package exec runs external commands.  It is Go's os/exec restricted to the
// process primitives this host actually offers: synchronous spawn, inherited
// standard handles, and a CRT pipe for capture.  There are no goroutines, so
// there is no concurrent copy and no process handle to signal.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/os/exec/exec.go, src/os/exec/lp_windows.go,
//         src/syscall/exec_windows.go (appendEscapeArg / makeCmdLine),
//         src/os/exec/lp_windows_test.go, src/os/exec/exec_test.go
// API map:
//   Cmd                                -> class exec_Cmd
//   Command                            -> exec.command
//   CommandContext                     -> deferred: no Context / goroutines
//   Cmd.Path / Args / Env / Dir /
//   Stdout / Stderr / Process          -> same fields on exec_Cmd
//   Cmd.Stdin                          -> deferred: no stdin redirection
//   Cmd.String                         -> exec_Cmd.string()
//   Cmd.Output / CombinedOutput        -> exec_Cmd.output / combined_output
//   Cmd.Run / Start / Wait             -> exec_Cmd.run / start / wait
//   Cmd.ProcessState.ExitCode()        -> exec_Cmd.exit_code
//   Cmd.Environ                        -> exec_Cmd.environ (Env as stored)
//   ExitError (and Output's Stderr)    -> class exec_ExitError; the captured
//                                         bytes also ride on
//                                         exec_OutputResult.stderr
//   Error (Name, Err)                  -> class exec_Error
//   ErrNotFound                        -> exec.ErrNotFound
//   LookPath                           -> exec.look_path (exec_LookPathResult)
//   syscall.EscapeArg                  -> exec.escape_arg
//   syscall.makeCmdLine                -> exec.command_line (pure, exported)
//   StdinPipe / StdoutPipe / StderrPipe -> deferred: needs process handles
//   Cmd.ExtraFiles / SysProcAttr       -> deferred: no StartProcess
//   Process.Kill / Signal / Release /
//   Wait                               -> deferred: no process handle
//   Cmd.Cancel / Cmd.WaitDelay         -> deferred: no Context
//   Output with a caller Stdout set    -> deferred: Output always buffers
//
// Deviations:
//   * Children start through the C runtime: c.spawn(_spawnvp, _P_WAIT) with a
//     rendered argv for capture, and the same c.spawn behind a cmd.exe line for
//     Env/Dir (a child environment cannot be set with _spawnvp).  Go passes an
//     os.ProcAttr; here cmd.exe parses the command line, so Env and Dir are
//     rendered as `set "K=V" && ` / `cd /d "<dir>" && ` prefixes and the
//     program+args run is parenthesised: `(prog args)`.  A leading `(` stops
//     the CRT's own command-line splitting from re-deciding where the program
//     ends, which is what keeps Go's quoting meaningful here.  With Env and
//     Dir both empty the argv goes straight to c.spawn, so the child sees
//     exactly the strings this package escaped.
//   * Env replaces nothing: `set` starts from the inherited environment, so
//     the child is the parent environment plus the given values, never a leak
//     of this process.  Empty Env inherits, as in Go.  Go rejects a non-equal
//     NAME=VALUE at Start; cmd's `set` reports the same failure by leaving the
//     command to run with the inherited value.
//   * Start is synchronous: _P_WAIT has no create-then-collect split, and
//     without goroutines there is nothing to reap later.  start() runs the
//     command, stores its status in process / exit_code, and wait() returns
//     that stored status.  run() is start() + wait().
//   * Exit status: c.spawn and cmd /c both return the child's exit code
//     directly (verified: exit 3 -> 3).  A failed spawn returns -1; start()
//     then reports Go's exec_Error ("exec: \"name\": executable file not found
//     in %PATH%") and leaves exit_code at -1, while output() and
//     combined_output() report the same error with empty bytes.
//   * Stdout/Stderr writers are filled after the child exits, from the buffers
//     the pipes captured.  Go copies concurrently; the bytes are identical but
//     a relying-on-streaming program sees them only at the end.  run() with no
//     writers lets the child inherit this process's handles, as Go does with
//     nil Stdout/Stderr.  output() always captures stdout; when Stderr is nil
//     the captured stderr bytes ride on exec_OutputResult.stderr, which is the
//     role Go's ExitError.Stderr plays (errors_Error cannot carry a class).
//     A caller Stderr writer receives those bytes instead and result.stderr
//     stays empty, matching Go's captureErr split.
//   * Capture uses CRT pipes (c.pipe / c.dup2 / c.read_fd): every descriptor
//     is put in binary mode so CRLF survives, the child inherits fd 1 and fd 2
//     (one pipe each, so stdout and stderr stay apart; CombinedOutput points
//     both at one pipe), and all are restored before any of this process's own
//     output.  Each pipe is 64 KiB and is drained only after the child exits,
//     so a child that writes more than 64 KiB to one stream blocks forever;
//     callers must keep child output small.
//   * Cmd.Stdin is absent: the CRT spawn path has no way to hand a byte
//     stream to a synchronous child other than a file, so a command that reads
//     stdin reads the parent's stdin, the same as Go with a nil Stdin.  This
//     is a scope limit of this implementation, not of the host: Win32
//     CreateProcessA + CreatePipe can redirect all three handles (see
//     DEFERRED.md), it just needs a process API this package does not expose.
//   * Errors are classes: exec_Error carries (name, err) and formats as Go's
//     `exec: "name": err`; exec_ExitError carries (code, stderr).  errors_Error
//     is the only transport because its error() is the sole formatter, so
//     exec.is_exit_error recognises an ExitError by its message ("exit status "
//     + digits) instead of a type assertion.  Identity comparison cannot work
//     across construction; the message check is exact for what this package
//     produces.
//   * exec.command does NOT call look_path (Go's Command does).  The Cmd keeps
//     the caller's name and lets the child resolve it, so a relative name
//     resolves against Dir; a caller that needs the resolved path calls
//     exec.look_path first (or exec.command_looked_up).  Cmd.string() reports
//     the original name, matching Go's TestStringPathNotResolved shape for an
//     unresolved command.
//   * exec.look_path searches the current directory first (CreateProcess
//     order), then each PATH entry, with PATHEXT candidates appended to an
//     extensionless name.  Go's ErrDot / NoDefaultCurrentDirectoryInExePath
//     handling and the "extension already in PATHEXT" shortcut are not
//     reproduced; that means look_path can return a relative `.\name` for a
//     command Go would refuse.  The result is the path as found, not always
//     absolute (Go's lp_windows tests compare the same way).
//   * Go panics on Output/CombinedOutput when Stdout (or CombinedOutput's
//     Stderr) is already set.  xllvm has no panic, so they return an
//     errors_Error ("exec: Stdout already set") instead.

// ---- errors and sentinels --------------------------------------------------

/// ErrNotFound is the error resulting if a path search failed to find an
/// executable file (Go's exec.ErrNotFound).
export let exec_ErrNotFound = errors_Error("executable file not found in %PATH%")

/// exec_Error is Go's *exec.Error: the name that failed to resolve plus the
/// underlying reason.
export class exec_Error {
    /// The file name the error is about.
    public let mutable name: string
    /// The underlying error (for example exec_ErrNotFound).
    public let mutable err: errors_Error
    public new(name: string, err: errors_Error) {
        this.name = name
        this.err = err
    }
    /// Implement Go's `Error() string`: exec: "name": underlying.
    public function error() -> string {
        return "exec: " + strconv.quote(this.name) + ": " + this.err.error()
    }
}

/// exec_ExitError is Go's *exec.ExitError: the child exited unsuccessfully.
/// stderr holds what output() captured of standard error (empty otherwise).
export class exec_ExitError {
    /// The exit status of the command.
    public let mutable code: integer
    /// Standard error captured by output(), as bytes.
    public let mutable stderr: [integer]
    public new(code: integer, stderr: [integer]) {
        this.code = code
        this.stderr = stderr
    }
    /// Implement Go's `Error() string`: exit status N.
    public function error() -> string {
        return "exit status " + strconv.itoa(this.code)
    }
}

/// exec_is_exit_error reports whether err is an ExitError.
///
/// Go asserts the type; X has no interface values and errors_Error cannot carry
/// a class identity through error(), so the check is the ExitError message
/// shape: "exit status " followed by decimal digits and nothing else.  This is
/// exact for messages this package produces.
export function exec_is_exit_error(err: errors_Error) -> boolean {
    if err == null {
        return false
    }
    let s = err.error()
    if !strings.has_prefix(s, "exit status ") {
        return false
    }
    let tail = s.substring(12, string_length(s))
    if string_length(tail) == 0 {
        return false
    }
    let mut i = 0
    while i < string_length(tail) {
        let b = strings.byte(tail, i)
        if b < 48 || b > 57 {
            return false
        }
        i = i + 1
    }
    return true
}

/// exec_OutputResult is Go's ([]byte, error) pair from Output/CombinedOutput.
/// stderr carries the captured standard error when the command failed; Go keeps
/// it on the ExitError instead, which errors_Error cannot carry here.
export class exec_OutputResult {
    /// The captured stdout bytes (empty on failure to start).
    public let mutable output: [integer]
    /// The error (null on success).
    public let mutable err: errors_Error
    /// The captured stderr bytes (Output only; empty otherwise).
    public let mutable stderr: [integer]
    public new(output: [integer], err: errors_Error) {
        let none: [integer] = []
        this.output = output
        this.err = err
        this.stderr = none
    }
}

/// exec_LookPathResult is Go's (string, error) pair from LookPath.
export class exec_LookPathResult {
    /// The resolved path ("" on failure).
    public let mutable path: string
    /// The error (null on success).
    public let mutable err: errors_Error
    public new(path: string, err: errors_Error) {
        this.path = path
        this.err = err
    }
}

/// exec_Process is Go's os.Process as seen from Cmd: an identifier for the
/// child plus its exit status.
export class exec_Process {
    /// The child's pid when known.  The synchronous spawn primitives do not
    /// expose it, so this is 0.
    public let mutable pid: integer
    /// The exit status, filled in by start/wait.
    public let mutable exit_code: integer
    public new(pid: integer) {
        this.pid = pid
        this.exit_code = 0
    }
}

/// exec_CommandResult is the (cmd, err) pair exec.command_looked_up returns.
export class exec_CommandResult {
    /// The command (null when err is set).
    public let mutable cmd: exec_Cmd
    /// The error (null on success).
    public let mutable err: errors_Error
    public new(cmd: exec_Cmd, err: errors_Error) {
        this.cmd = cmd
        this.err = err
    }
}

// ---- C-string plumbing -----------------------------------------------------

// exec_PointerSlot is a one-field class used as the pointer-sized cell when
// writing an argv slot: a class instance is a contiguous block of 8-byte
// fields, and memcpy copies bytes, so the *source* of the copy must be a
// location that holds the pointer.  `s as *()` points at the string's bytes,
// not at a pointer, which is why the value goes through this cell.
class exec_PointerSlot {
    public let mutable value: *()
    public new() {
        this.value = null
    }
}

// exec_FdPair is the out-parameter for c.pipe: one 8-byte slot holding the two
// 32-bit descriptors as `read | (write << 32)`.
class exec_FdPair {
    public let mutable value: integer
    public new() {
        this.value = 0
    }
}

// exec_IntegerSlot is a one-field class used as the 8-byte out-parameter for
// the pipe descriptor accessors.
class exec_IntegerSlot {
    public let mutable value: integer
    public new() {
        this.value = 0
    }
}

// exec_c_string copies s into a NUL-terminated calloc block.
function exec_c_string(s: string) -> *() {
    let n = string_length(s)
    let buffer = c.calloc(n + 1, 1)
    if n > 0 {
        c.memcpy(buffer, s as *(), n)
    }
    return buffer
}

// exec_read_fd_all drains fd into an [integer] byte list.
function exec_read_fd_all(fd: integer) -> [integer] {
    let out: [integer] = []
    let chunk = c.calloc(4097, 1)
    let mut stop = false
    while !stop {
        let n = c.read_fd(fd, chunk, 4096)
        if n <= 0 {
            stop = true
        } else {
            let mut k = 0
            while k < n {
                let one = (((((chunk as integer) + k) as *()) as string))[0]
                out.push((one as integer) & 0xFF)
                k = k + 1
            }
        }
    }
    c.free(chunk)
    return out
}

// exec_write_bytes hands every byte of bytes[0:n] to w.
function exec_write_bytes(w: io_Writer, bytes: [integer], n: integer) -> errors_Error {
    let mut off = 0
    while off < n {
        let r = w.write(bytes, off, n - off)
        if r.err != null {
            return r.err
        }
        if r.n <= 0 {
            return errors_Error("exec: write made no progress")
        }
        off = off + r.n
    }
    return null
}

// ---- command line rendering (lp_windows / syscall exec_windows) ------------

// exec_append_quoted is Go's appendEscapeArg: append s to b, quoting it so
// CommandLineToArgvW / cmd read it back as the original single argument.
function exec_append_quoted(b: string, s: string) -> string {
    let total = string_length(s)
    if total == 0 {
        return b + "\"\""
    }
    let mut needs_backslash = false
    let mut has_space = false
    let mut i = 0
    while i < total {
        let ch = strings.byte(s, i)
        if ch == 34 || ch == 92 {
            needs_backslash = true
        } else if ch == 32 || ch == 9 {
            has_space = true
        }
        i = i + 1
    }
    if !needs_backslash && !has_space {
        return b + s
    }
    if !needs_backslash {
        return b + "\"" + s + "\""
    }
    let mut out = b
    if has_space {
        out = out + "\""
    }
    let mut slashes = 0
    let mut k = 0
    while k < total {
        let ch = strings.byte(s, k)
        if ch == 92 {
            slashes = slashes + 1
            out = out + "\\"
        } else if ch == 34 {
            // Double the pending backslash run, then the quote's own escape.
            let mut d = 0
            while d < slashes {
                out = out + "\\"
                d = d + 1
            }
            out = out + "\\" + "\""
            slashes = 0
        } else {
            slashes = 0
            out = out + s.substring(k, k + 1)
        }
        k = k + 1
    }
    if has_space {
        let mut d = 0
        while d < slashes {
            out = out + "\\"
            d = d + 1
        }
        out = out + "\""
    }
    return out
}

/// exec_escape_arg is Go's syscall.EscapeArg: quote s the way
/// CommandLineToArgvW unquotes it.  An empty string becomes `""`; a string
/// with no quote, backslash, space or tab is returned unchanged; a string with
/// spaces but no quotes/backslashes is wrapped in quotes; otherwise a run of
/// backslashes before a quote is doubled, each quote is escaped with one
/// backslash, and when the argument needed quoting a trailing backslash run is
/// also doubled before the closing quote.
export function exec_escape_arg(s: string) -> string {
    return exec_append_quoted("", s)
}

/// exec_command_line renders argv the way Go's Cmd does on Windows: each
/// element through exec_escape_arg, joined by single spaces.  This is the pure
/// function exercised by lp_windows_test.go's quoting table.
export function exec_command_line(args: [string]) -> string {
    let out = ""
    let mut i = 0
    while i < args.length() {
        if i > 0 {
            out = out + " "
        }
        out = exec_append_quoted(out, args[i])
        i = i + 1
    }
    return out
}

// exec_quote_word wraps a literal (a path, a NAME=VALUE) in double quotes so
// cmd keeps it as one word.  An embedded quote in a path cannot occur on this
// host; `set "K=V"` would be broken by one, and Go rejects such values too.
function exec_quote_word(s: string) -> string {
    return "\"" + s + "\""
}

// ---- exit status -----------------------------------------------------------

// exec_decode_status maps the spawn return value to an exit code.  -1 means
// the child could not be created.
function exec_decode_status(status: integer) -> integer {
    if status < 0 {
        return 1
    }
    return status
}

// ---- pipe capture ----------------------------------------------------------

/// exec_CaptureResult is the outcome of a capture run: the bytes read from the
/// child's two handles, its exit status, and whether it could be created.
export class exec_CaptureResult {
    /// Standard output bytes.
    public let mutable bytes: [integer]
    /// Standard error bytes (empty when the streams were merged or the child
    /// could not be created).
    public let mutable err_bytes: [integer]
    /// The child's exit status.
    public let mutable code: integer
    /// True when the child could not be created (c.spawn returned -1).
    public let mutable failed: boolean
    public new(bytes: [integer], err_bytes: [integer], code: integer, failed: boolean) {
        this.bytes = bytes
        this.err_bytes = err_bytes
        this.code = code
        this.failed = failed
    }
}

// exec_spawn_argv runs `args` through c.spawn with no capture, returning the
// exit status (-1 when the child could not be created).  The C strings are
// leaked deliberately: _P_WAIT is synchronous and the count is bounded by the
// argument list.
function exec_spawn_argv(args: [string]) -> integer {
    let count = args.length()
    if count == 0 {
        return -1
    }
    let strings_list: [*()] = []
    let mut i = 0
    while i < count {
        strings_list.push(exec_c_string(args[i]))
        i = i + 1
    }
    let argv = c.calloc((count + 1) * 8, 1)
    let cell = exec_PointerSlot()
    let mut k = 0
    while k < count {
        cell.value = strings_list[k]
        c.memcpy(((argv as integer) + k * 8) as *(), cell as *(), 8)
        k = k + 1
    }
    let program = args[0]
    return c.spawn(program, argv)
}

// exec_open_pipe makes one 64 KiB pipe in binary mode and writes its two
// descriptors through the two out-parameters.
function exec_open_pipe(read_fd: *(), write_fd: *()) -> boolean {
    let fds = exec_FdPair()
    if c.pipe(fds as *(), 65536) != 0 {
        return false
    }
    let rd = fds.value & 0xFFFFFFFF
    let wr = (fds.value >> 32) & 0xFFFFFFFF
    c.setmode(rd, 0x8000)
    c.setmode(wr, 0x8000)
    let rd_slot = exec_IntegerSlot()
    rd_slot.value = rd
    c.memcpy(read_fd, rd_slot as *(), 8)
    let wr_slot = exec_IntegerSlot()
    wr_slot.value = wr
    c.memcpy(write_fd, wr_slot as *(), 8)
    return true
}

// exec_spawn_capture runs `args` with standard output on its own pipe and, when
// merge_stderr is false, standard error on a second pipe.  Each pipe holds
// 64 KiB, which is the whole reason children must keep their output modest: a
// synchronous child that fills a pipe blocks and never exits.  The handles are
// restored before returning so this process's own output still reaches its
// console.
function exec_spawn_capture(args: [string], merge_stderr: boolean) -> exec_CaptureResult {
    let empty: [integer] = []
    if args.length() == 0 {
        return exec_CaptureResult(empty, empty, 1, true)
    }
    let out_rd_slot = exec_IntegerSlot()
    let out_wr_slot = exec_IntegerSlot()
    if !exec_open_pipe(out_rd_slot as *(), out_wr_slot as *()) {
        return exec_CaptureResult(empty, empty, 1, false)
    }
    let out_rd = out_rd_slot.value
    let out_wr = out_wr_slot.value

    let mut merge = merge_stderr
    let err_rd_slot = exec_IntegerSlot()
    let err_wr_slot = exec_IntegerSlot()
    if !merge {
        if !exec_open_pipe(err_rd_slot as *(), err_wr_slot as *()) {
            merge = true
        }
    }
    let err_rd = err_rd_slot.value
    let err_wr = err_wr_slot.value

    let saved_out = c.dup(1)
    let saved_err = c.dup(2)
    c.dup2(out_wr, 1)
    if merge {
        c.dup2(out_wr, 2)
    } else {
        c.dup2(err_wr, 2)
    }

    let rc = exec_spawn_argv(args)

    c.dup2(saved_err, 2)
    c.dup2(saved_out, 1)
    c.close_fd(saved_err)
    c.close_fd(saved_out)
    c.close_fd(out_wr)
    if !merge {
        c.close_fd(err_wr)
    }

    let out_bytes = exec_read_fd_all(out_rd)
    c.close_fd(out_rd)
    let mut err_bytes = empty
    if !merge {
        err_bytes = exec_read_fd_all(err_rd)
        c.close_fd(err_rd)
    }
    let mut failed = false
    if rc < 0 {
        failed = true
    }
    return exec_CaptureResult(out_bytes, err_bytes, exec_decode_status(rc), failed)
}

// ---- Cmd -------------------------------------------------------------------

/// exec_Cmd is Go's exec.Cmd with the fields this host can honour.
export class exec_Cmd {
    /// The command to run (Go's Cmd.Path).  Kept as the caller wrote it:
    /// command() does not resolve it (see the header).
    public let mutable path: string
    /// The argument vector, including the command as element 0.
    public let mutable args: [string]
    /// The child environment as NAME=VALUE strings.  Empty means inherit.
    public let mutable env: [string]
    /// The child working directory.  Empty means inherit.
    public let mutable dir: string
    /// Where to send the child's standard output (null: inherit).
    public let mutable stdout: io_Writer
    /// Where to send the child's standard error (null: inherit).
    public let mutable stderr: io_Writer
    /// Set by start() (and run()); null before that.
    public let mutable process: exec_Process
    /// The exit status of the last start()/run(), -1 before one ran.
    public let mutable state_code: integer
    /// True once start() or run() has completed.
    public let mutable started: boolean

    public new(path: string, args: [string]) {
        let no_env: [string] = []
        let no_stdout: io_Writer = null
        let no_stderr: io_Writer = null
        let no_process: exec_Process = null
        this.path = path
        this.args = args
        this.env = no_env
        this.dir = ""
        this.stdout = no_stdout
        this.stderr = no_stderr
        this.process = no_process
        this.state_code = -1
        this.started = false
    }

    /// string returns a human-readable description of the command (Go's
    /// Cmd.String).  It is for debugging, not shell input.
    public function string() -> string {
        let out = this.path
        let mut i = 1
        while i < this.args.length() {
            out = out + " " + this.args[i]
            i = i + 1
        }
        return out
    }

    /// exit_code returns the process exit status (Go's
    /// Cmd.ProcessState.ExitCode).  It is -1 before the command has run.
    public function exit_code() -> integer {
        return this.state_code
    }

    // needs_shell reports whether Env or Dir forces the cmd.exe rendering: a
    // child environment and a working directory cannot be given to _spawnvp.
    function needs_shell() -> boolean {
        if this.env.length() > 0 {
            return true
        }
        if string_length(this.dir) > 0 {
            return true
        }
        return false
    }

    // shell_argv renders this Cmd as a cmd.exe invocation: `cmd.exe /c
    // "<prefix><group>"`, where prefix is the cd/set chain and group is the
    // parenthesised program+args.  The inner line is one token because it is
    // /c's argument.
    function shell_argv() -> [string] {
        let inner = ""
        if string_length(this.dir) > 0 {
            inner = inner + "cd /d " + exec_quote_word(this.dir) + " && "
        }
        let mut i = 0
        while i < this.env.length() {
            inner = inner + "set " + exec_quote_word(this.env[i]) + " && "
            i = i + 1
        }
        inner = inner + "(" + exec_command_line(this.args) + ")"
        let out: [string] = []
        out.push("cmd.exe")
        out.push("/c")
        out.push(inner)
        return out
    }

    // spawn_argv returns what to spawn for this Cmd.
    function spawn_argv() -> [string] {
        if this.needs_shell() {
            return this.shell_argv()
        }
        return this.args
    }

    // finish records the exit status and process (Go's Wait bookkeeping).
    function finish(code: integer) {
        this.state_code = code
        this.started = true
        let p = exec_Process(0)
        p.exit_code = code
        this.process = p
    }

    /// start executes the command now and remembers its status (Go's Start is
    /// asynchronous; see the header).  It returns an errors_Error when the
    /// command exits unsuccessfully, matching Wait's contract.
    public function start() -> errors_Error {
        if string_length(this.path) == 0 && this.args.length() == 0 {
            return errors_Error("exec: no command")
        }
        if this.started {
            return errors_Error("exec: already started")
        }
        if this.stdout == null && this.stderr == null {
            // No writers: the child inherits both handles.
            let raw = exec_spawn_argv(this.spawn_argv())
            if raw < 0 {
                return exec_start_error(this.path)
            }
            this.finish(exec_decode_status(raw))
            return exec_status_error(this.state_code, [])
        }
        // A writer is set: capture both streams separately, then hand each
        // writer its own bytes.
        let result = exec_spawn_capture(this.spawn_argv(), false)
        if result.failed {
            return exec_start_error(this.path)
        }
        this.finish(result.code)
        let mut write_err: errors_Error = null
        if this.stdout != null {
            write_err = exec_write_bytes(this.stdout, result.bytes, result.bytes.length())
        }
        if this.stderr != null {
            let e = exec_write_bytes(this.stderr, result.err_bytes, result.err_bytes.length())
            if write_err == null {
                write_err = e
            }
        }
        if result.code != 0 {
            return exec_status_error(result.code, [])
        }
        return write_err
    }

    /// wait returns the status recorded by start() (Go's Wait; synchronous
    /// here).  It is an errors_Error when the command did not start or exited
    /// unsuccessfully.
    public function wait() -> errors_Error {
        if !this.started {
            return errors_Error("exec: not started")
        }
        return exec_status_error(this.state_code, [])
    }

    /// run starts the command and waits for it (Go's Cmd.Run).
    public function run() -> errors_Error {
        let e = this.start()
        if e != null {
            return e
        }
        return this.wait()
    }

    /// output runs the command and returns its standard output (Go's
    /// Cmd.Output).  With no stderr writer, standard error is captured into
    /// the returned ExitError; with one, the writer receives it as well.
    public function output() -> exec_OutputResult {
        if this.stdout != null {
            let none: [integer] = []
            return exec_OutputResult(none, errors_Error("exec: Stdout already set"))
        }
        let result = exec_spawn_capture(this.spawn_argv(), false)
        if result.failed {
            let none: [integer] = []
            return exec_OutputResult(none, exec_start_error(this.path))
        }
        this.finish(result.code)
        if this.stderr != null {
            let e = exec_write_bytes(this.stderr, result.err_bytes, result.err_bytes.length())
            if e != null {
                let none: [integer] = []
                return exec_OutputResult(none, e)
            }
        }
        if result.code != 0 {
            let r = exec_OutputResult(result.bytes, exec_status_error(result.code, result.err_bytes))
            // Go sets ExitError.Stderr only when Stderr was nil (captureErr);
            // with a caller writer the bytes went there instead.
            if this.stderr == null {
                r.stderr = result.err_bytes
            }
            return r
        }
        return exec_OutputResult(result.bytes, null)
    }

    /// combined_output runs the command and returns its combined standard
    /// output and standard error (Go's Cmd.CombinedOutput).
    public function combined_output() -> exec_OutputResult {
        if this.stdout != null {
            let none: [integer] = []
            return exec_OutputResult(none, errors_Error("exec: Stdout already set"))
        }
        if this.stderr != null {
            let none: [integer] = []
            return exec_OutputResult(none, errors_Error("exec: Stderr already set"))
        }
        let result = exec_spawn_capture(this.spawn_argv(), true)
        if result.failed {
            let none: [integer] = []
            return exec_OutputResult(none, exec_start_error(this.path))
        }
        this.finish(result.code)
        let r = exec_OutputResult(result.bytes, null)
        if result.code != 0 {
            r.err = exec_status_error(result.code, result.bytes)
        }
        return r
    }

    /// environ returns a copy of this Cmd's environment (Go's Cmd.Environ).
    /// Because Env empty means "inherit", this returns Env as stored: the
    /// process environment is not enumerable here (see the header).
    public function environ() -> [string] {
        let out: [string] = []
        let mut i = 0
        while i < this.env.length() {
            out.push(this.env[i])
            i = i + 1
        }
        return out
    }
}

// exec_status_error returns null for a zero status and an ExitError carrying
// the Go message (and, for output callers, the captured stderr bytes).
function exec_status_error(code: integer, stderr: [integer]) -> errors_Error {
    if code == 0 {
        return null
    }
    let ee = exec_ExitError(code, stderr)
    return errors_Error(ee.error())
}

// exec_start_error is Go's start failure: exec_Error{Name, ErrNotFound}, the
// shape `exec: "x": executable file not found in %PATH%`.
function exec_start_error(name: string) -> errors_Error {
    let e = exec_Error(name, exec_ErrNotFound)
    return errors_Error(e.error())
}

// ---- constructors ----------------------------------------------------------

/// command returns the exec_Cmd to run `name` with `args` (Go's exec.Command).
/// Path and args are set; dir, env and the writers start empty (inherit).  The
/// name is not resolved (see the header): call look_path first if the resolved
/// path matters.
export function exec_command(name: string, args: [string]) -> exec_Cmd {
    let argv: [string] = []
    argv.push(name)
    let mut i = 0
    while i < args.length() {
        argv.push(args[i])
        i = i + 1
    }
    return exec_Cmd(name, argv)
}

/// command_looked_up is exec_look_path followed by exec.command: the resolved
/// path becomes Path and argv[0], or the pair carries the lookup error, which
/// is Go's shape for a Command whose name cannot be found.
export function exec_command_looked_up(name: string, args: [string]) -> exec_CommandResult {
    let found = exec_look_path(name)
    if found.err != null {
        return exec_CommandResult(null, found.err)
    }
    let cmd = exec_command(found.path, args)
    return exec_CommandResult(cmd, null)
}

// ---- LookPath --------------------------------------------------------------

// exec_has_separator reports whether name contains a path separator (either
// slash or backslash).
function exec_has_separator(name: string) -> boolean {
    let mut i = 0
    while i < string_length(name) {
        let b = strings.byte(name, i)
        if b == 92 || b == 47 {
            return true
        }
        i = i + 1
    }
    return false
}

// exec_has_ext is Go's hasExt: a '.' after the last separator.
function exec_has_ext(name: string) -> boolean {
    let dot = strings.last_index(name, ".")
    if dot < 0 {
        return false
    }
    let sep = strings.last_index_any(name, ":\\/")
    return sep < dot
}

// exec_test_executable tries one candidate and every PATHEXT suffix, returning
// the first that exists, or "".
function exec_test_executable(candidate: string, exts: [string]) -> string {
    if exec_has_ext(candidate) {
        if c.access(candidate, 0) == 0 {
            return candidate
        }
    }
    let mut i = 0
    while i < exts.length() {
        let f = candidate + exts[i]
        if c.access(f, 0) == 0 {
            return f
        }
        i = i + 1
    }
    // A name with an extension outside PATHEXT may still be the file itself
    // (Go's findExecutable reports ErrNotExist there; both are failures).
    if !exec_has_ext(candidate) {
        if c.access(candidate, 0) == 0 {
            return candidate
        }
    }
    return ""
}

// exec_path_ext returns PATHEXT as lower-case entries with a leading dot (Go's
// pathExt), defaulting to .com/.exe/.bat/.cmd when unset.
function exec_path_ext() -> [string] {
    let raw = exec_env_value("PATHEXT")
    let out: [string] = []
    if string_length(raw) == 0 {
        out.push(".com")
        out.push(".exe")
        out.push(".bat")
        out.push(".cmd")
        return out
    }
    let parts = strings.split(raw, ";")
    let mut i = 0
    while i < parts.length() {
        let e = strings.to_lower(parts[i])
        if string_length(e) > 0 {
            if strings.byte(e, 0) == 46 {
                out.push(e)
            } else {
                out.push("." + e)
            }
        }
        i = i + 1
    }
    return out
}

// exec_walk_env finds NAME in an environment block (a double-NUL list of
// NAME=VALUE C strings) and returns its value, or "".
function exec_walk_env(block: *(), name: string) -> string {
    let mut off = 0
    let prefix = name + "="
    loop {
        let entry = (((block as integer) + off) as *()) as string
        let n = string_length(entry)
        if n == 0 {
            return ""
        }
        if strings.has_prefix(entry, prefix) {
            return entry.substring(string_length(prefix), n)
        }
        off = off + n + 1
    }
    return ""
}

// exec_env_value reads NAME from the start-time environment block, falling
// back to c.getenv_string (which sees a putenv done in this process).
function exec_env_value(name: string) -> string {
    let block = c.environment_block()
    if block != null {
        let v = exec_walk_env(block, name)
        c.free_environment_block(block)
        if string_length(v) > 0 {
            return v
        }
    }
    return c.getenv_string(name, "")
}

/// look_path searches for an executable named `file` (Go's exec.LookPath).  It
/// tests the name directly when it contains a separator, otherwise the current
/// directory and then each PATH directory, appending PATHEXT candidates to an
/// extensionless name.  The result's err is an exec_Error wrapping
/// exec.ErrNotFound on failure.
export function exec_look_path(file: string) -> exec_LookPathResult {
    if string_length(file) == 0 {
        let e = exec_Error(file, exec_ErrNotFound)
        return exec_LookPathResult("", errors_Error(e.error()))
    }
    let exts = exec_path_ext()
    if exec_has_separator(file) {
        let hit = exec_test_executable(file, exts)
        if string_length(hit) > 0 {
            return exec_LookPathResult(hit, null)
        }
        let e = exec_Error(file, exec_ErrNotFound)
        return exec_LookPathResult("", errors_Error(e.error()))
    }
    // current directory first, like CreateProcess
    let hit_local = exec_test_executable(".\\" + file, exts)
    if string_length(hit_local) > 0 {
        return exec_LookPathResult(hit_local, null)
    }
    let path_var = exec_env_value("PATH")
    let dirs = strings.split(path_var, ";")
    let mut i = 0
    while i < dirs.length() {
        let dir = strings.trim_space(dirs[i])
        if string_length(dir) > 0 {
            let hit = exec_test_executable(dir + "\\" + file, exts)
            if string_length(hit) > 0 {
                return exec_LookPathResult(hit, null)
            }
        }
        i = i + 1
    }
    let e = exec_Error(file, exec_ErrNotFound)
    return exec_LookPathResult("", errors_Error(e.error()))
}
