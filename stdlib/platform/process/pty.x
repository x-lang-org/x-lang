// X standard library: pseudo-terminal helpers (module pty)
//
// POSIX: openpty via /dev/ptmx (posix_openpt/grantpt/unlockpt/ptsname), spawn
// a child attached to the slave as its controlling terminal in a new session,
// resize the terminal window (TIOCSWINSZ) and query isatty.  The master and
// slave descriptors are distinct POSIX file descriptors owned by the caller.
//
// Windows: implemented with the ConPTY API (CreatePseudoConsole,
// ResizePseudoConsole, ClosePseudoConsole).  pty.open creates a pseudoconsole
// session with an initial 80x24 window and returns one X io handle aliased as
// both master and slave (name "conpty"); close it once with pty.close or
// io.close.  pty.spawn attaches a child process to that pseudoconsole through
// PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE; pty.read/pty.write transfer bytes over
// the pseudoconsole's input and output pipes.  Closing the pseudoconsole
// terminates any attached client process.
//
// pty.read, pty.write, pty.write_all and pty.close are cross-platform helpers:
// they use POSIX file descriptor primitives on Unix and X io handles on
// Windows.  A pty read blocks until terminal output is available; on Windows
// it also drains pending output and reports an empty Bytes result (EOF) once
// the attached client has exited.  Closing the pty handle releases the session
// and its pipes.

module pty

import bytes
import errors
import io
import os
import process

record PtyPair {
    master: integer,
    slave: integer,
    name: string,
}

choice PtyStatus {
    exited(code: integer),
    signaled(signal: integer),
}

record PtyProcess {
    handle: integer,
}

function pty_open() -> Result<PtyPair, Error> {
    let (status, payload) = _runtime_pty_open()
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (master, slave, name) = payload
    return Result.ok(value: PtyPair(master: master, slave: slave, name: name))
}

function pty_spawn(program: string, arguments: [string] = [], working_directory: string = "", slave: integer) -> Result<PtyProcess, Error> {
    let (status, payload) = _runtime_pty_spawn(program, arguments, working_directory, slave)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: PtyProcess(handle: payload))
}

function pty_process_pid(proc: PtyProcess) -> Result<integer, Error> {
    let (status, payload) = _runtime_process_id(proc.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function pty_process_wait(proc: PtyProcess) -> Result<ProcessStatus, Error> {
    let (status, payload) = _runtime_process_wait(proc.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (kind, code) = payload
    if kind == 1 then {
        return Result.ok(value: ProcessStatus.signaled(signal: code))
    }
    return Result.ok(value: ProcessStatus.exited(code: code))
}

function pty_process_kill(proc: PtyProcess) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_kill(proc.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function pty_process_destroy(proc: PtyProcess) -> Result<unit, Error> {
    let (status, payload) = _runtime_process_destroy(proc.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function pty_resize(fd: integer, rows: integer, cols: integer) -> Result<unit, Error> {
    let mutable max_dimension = 65535
    if os.is_windows() then {
        max_dimension = 32767
    }
    if rows < 0 or cols < 0 or rows > max_dimension or cols > max_dimension then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "pty.resize: dimensions are out of range"))
    }
    let (status, payload) = _runtime_pty_resize(fd, rows, cols)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function pty_isatty(fd: integer) -> boolean {
    return _runtime_pty_isatty(fd)
}

function pty_read(master: integer, max_bytes: integer) -> Result<Bytes, Error> {
    if os.is_windows() then {
        return io.read(master, max_bytes)
    }
    let (status, payload) = _runtime_posix_read(master, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function pty_write(master: integer, data: Bytes) -> Result<integer, Error> {
    if os.is_windows() then {
        return io.write(master, data)
    }
    let (status, payload) = _runtime_posix_write(master, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function pty_write_all(master: integer, data: Bytes) -> Result<unit, Error> {
    let total = bytes.length(data)
    let mutable written = 0
    while written < total {
        let chunk = bytes.slice(data, written, total)
        let step = pty_write(master, chunk)
        when step is {
            Result.ok(value: count) => {
                if count <= 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.io_failure,
                        message: "pty.write_all: write made no progress"))
                }
                written += count
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: ())
}

function pty_close(fd: integer) -> Result<unit, Error> {
    if os.is_windows() then {
        return io.close(fd)
    }
    let (status, payload) = _runtime_posix_close(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}
