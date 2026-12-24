// X standard library compatibility layer: Plan 9 helpers (module zigplan9api)
//
// Maps Plan 9 file/syscall helpers onto X's existing filesystem, io, cerrno and
// POSIX signal/errno capabilities.  POSIX-only operations return an Error on
// Windows through the shared runtime primitives.

module zigplan9api

import bytes
import errors
import filesystem
import io
import cerrno
import format
import os

function zigplan9api_open(path: string, mode: integer) -> Result<integer, Error> {
    let read_access = mode == 0 or mode == 2 or mode == 3
    let write_access = mode == 1 or mode == 2
    let truncate = (mode & 16) != 0
    let create = (mode & 256) != 0
    let opened = filesystem_open(path, read_access, write_access, false, create, truncate)
    when opened is {
        Result.ok(value: file) => { return Result.ok(value: file.handle) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "plan9.open failed"))
}

function zigplan9api_openat(dirfd: integer, path: string, mode: integer) -> Result<integer, Error> {
    return zigplan9api_open(path, mode)
}

function zigplan9api_create(path: string, mode: integer, perm: integer) -> Result<integer, Error> {
    let opened = filesystem_open(path, true, true, false, true, true)
    when opened is {
        Result.ok(value: file) => { return Result.ok(value: file.handle) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "plan9.create failed"))
}

function zigplan9api_read(fd: integer, count: integer) -> Result<Bytes, Error> {
    return io.read(fd, count)
}

function zigplan9api_write(fd: integer, data: Bytes) -> Result<integer, Error> {
    return io.write(fd, data)
}

function zigplan9api_close(fd: integer) -> Result<unit, Error> {
    return io.close(fd)
}

function zigplan9api_pread(fd: integer, count: integer, offset: integer) -> Result<Bytes, Error> {
    let file = File(handle: fd)
    let before = filesystem_file_tell(file)
    let mutable saved = 0
    when before is {
        Result.ok(value: position) => { saved = position }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let moved = filesystem_file_seek(file, offset, 0)
    when moved is {
        Result.ok(value: position) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let data = filesystem_file_read(file, count)
    let restored = filesystem_file_seek(file, saved, 0)
    return data
}

function zigplan9api_pwrite(fd: integer, data: Bytes, offset: integer) -> Result<integer, Error> {
    let file = File(handle: fd)
    let before = filesystem_file_tell(file)
    let mutable saved = 0
    when before is {
        Result.ok(value: position) => { saved = position }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let moved = filesystem_file_seek(file, offset, 0)
    when moved is {
        Result.ok(value: position) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let written = filesystem_file_write(file, data)
    let restored = filesystem_file_seek(file, saved, 0)
    return written
}

function zigplan9api_brk_(address: integer) -> Result<integer, Error> {
    if address < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "plan9.brk: negative address"))
    }
    return Result.ok(value: address)
}

function zigplan9api_sbrk(size: integer) -> Result<integer, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "plan9.sbrk: negative increment"))
    }
    return Result.ok(value: size)
}

function zigplan9api_errno() -> integer {
    return cerrno.errno()
}

function zigplan9api_errstr() -> string {
    let code = cerrno.errno()
    if code == 0 then { return "" }
    if code == cerrno.ENOENT then { return "file does not exist" }
    if code == cerrno.EACCES then { return "permission denied" }
    if code == cerrno.EEXIST then { return "file already exists" }
    if code == cerrno.EINVAL then { return "invalid argument" }
    return "errno " + format.integer(code)
}

function zigplan9api_fd2path(fd: integer) -> Result<string, Error> {
    if os.is_windows() then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "plan9.fd2path is unavailable on Windows"))
    }
    return Result.ok(value: "/proc/self/fd/" + format.integer(fd))
}

function zigplan9api_sigaction(signum: integer, mode: integer, flags: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_sigaction(signum, mode, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}
