// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1 || windows

// Translated from go1.27.5 src/os/file_posix.go
module os

import internal.testlog
import runtime
import syscall
import time
import unsafe as _

// File.close closes the `File`, rendering it unusable for I/O.
// On files that support `File.set_deadline`, any pending I/O operations will
// be canceled and return immediately with an `err_closed` error.
// Close will return an error if it has already been called.
export function (mutable f: &File).close() -> Error {
    if f == nil {
        return err_invalid
    }
    return f.file.close()
}

// File.read_inner reads up to b.length() bytes from the File.
// It returns the number of bytes read and an error, if any.
function (mutable f: &File).read_inner(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = f.file.pfd.read(b)
    runtime::keep_alive(f)
    return (n, err)
}

// File.pread reads b.length() bytes from the File starting at byte offset off.
// It returns the number of bytes read and the error, if any.
// EOF is signaled by a zero count with err set to nil.
function (mutable f: &File).pread(b: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = f.file.pfd.pread(b, off)
    runtime::keep_alive(f)
    return (n, err)
}

// File.write_inner writes b.length() bytes to the File.
// It returns the number of bytes written and an error, if any.
function (mutable f: &File).write_inner(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = f.file.pfd.write(b)
    runtime::keep_alive(f)
    return (n, err)
}

// File.pwrite writes b.length() bytes to the File starting at byte offset off.
// It returns the number of bytes written and an error, if any.
function (mutable f: &File).pwrite(b: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = f.file.pfd.pwrite(b, off)
    runtime::keep_alive(f)
    return (n, err)
}

//go:linkname syscall_mode os.syscallMode
// syscall_mode returns the syscall-specific mode bits from Go's portable mode bits.
function syscall_mode(i: FileMode) -> uint32 {
    let mutable o: uint32 = 0
    o |= i.perm() as uint32
    if i & MODE_SETUID != 0 {
        o |= syscall::S_ISUID
    }
    if i & MODE_SETGID != 0 {
        o |= syscall::S_ISGID
    }
    if i & MODE_STICKY != 0 {
        o |= syscall::S_ISVTX
    }
    return o
}

//go:linkname chmod_inner os.chmod
// See docs in file.go:Chmod.
function chmod_inner(name: string, mode: FileMode) -> Error {
    let long_name = fix_long_path(name)
    let e = ignoring_eintr(function() -> Error {
        return syscall::chmod(long_name, syscall_mode(mode))
    })
    if e != nil {
        return &PathError { op: "chmod", path: name, err: e }
    }
    return nil
}

// See docs in file.go:(*File).Chmod.
function (mutable f: &File).chmod_inner(mode: FileMode) -> Error {
    {
        let err = f.check_valid("chmod")
        if err != nil {
            return err
        }
    }
    {
        let e = f.file.pfd.fchmod(syscall_mode(mode))
        if e != nil {
            return f.wrap_err("chmod", e)
        }
    }
    return nil
}

//go:linkname chown os.Chown
// chown changes the numeric uid and gid of the named file.
// If the file is a symbolic link, it changes the uid and gid of the link's target.
// A uid or gid of -1 means to not change that value.
// If there is an error, it will be of type `&PathError`.
// On Windows or Plan 9, Chown always returns the `syscall::EWINDOWS` or
// `syscall::EPLAN9` error, wrapped in `&PathError`.
export function chown(name: string, uid: integer, gid: integer) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return syscall::chown(name, uid, gid)
    })
    if e != nil {
        return &PathError { op: "chown", path: name, err: e }
    }
    return nil
}

//go:linkname lchown os.Lchown
// lchown changes the numeric uid and gid of the named file.
// If the file is a symbolic link, it changes the uid and gid of the link itself.
// If there is an error, it will be of type `&PathError`.
// On Windows, it always returns the `syscall::EWINDOWS` error, wrapped
// in `&PathError`.
export function lchown(name: string, uid: integer, gid: integer) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return syscall::lchown(name, uid, gid)
    })
    if e != nil {
        return &PathError { op: "lchown", path: name, err: e }
    }
    return nil
}

// File.chown changes the numeric uid and gid of the named file.
// If there is an error, it will be of type `&PathError`.
// On Windows, it always returns the `syscall::EWINDOWS` error, wrapped
// in `&PathError`.
export function (mutable f: &File).chown(uid: integer, gid: integer) -> Error {
    {
        let err = f.check_valid("chown")
        if err != nil {
            return err
        }
    }
    {
        let e = f.file.pfd.fchown(uid, gid)
        if e != nil {
            return f.wrap_err("chown", e)
        }
    }
    return nil
}

// File.truncate changes the size of the file.
// It does not change the I/O offset.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).truncate(size: int64) -> Error {
    {
        let err = f.check_valid("truncate")
        if err != nil {
            return err
        }
    }
    {
        let e = f.file.pfd.ftruncate(size)
        if e != nil {
            return f.wrap_err("truncate", e)
        }
    }
    return nil
}

// File.sync commits the current contents of the file to stable storage.
// Typically, this means flushing the file system's in-memory copy
// of recently written data to disk.
export function (mutable f: &File).sync() -> Error {
    {
        let err = f.check_valid("sync")
        if err != nil {
            return err
        }
    }
    {
        let e = f.file.pfd.fsync()
        if e != nil {
            return f.wrap_err("sync", e)
        }
    }
    return nil
}

//go:linkname chtimes os.Chtimes
// chtimes changes the access and modification times of the named
// file, similar to the Unix utime() or utimes() functions.
// A zero `time::Time` value will leave the corresponding file time unchanged.
// The underlying filesystem may truncate or round the values to a
// less precise time unit.
// If there is an error, it will be of type `&PathError`.
export function chtimes(name: string, atime: time::Time, mtime: time::Time) -> Error {
    let utimes = chtimes_utimes(atime, mtime)
    {
        let e = syscall::utimes_nano(fix_long_path(name), utimes[0..])
        if e != nil {
            return &PathError { op: "chtimes", path: name, err: e }
        }
    }
    return nil
}

//go:linkname chtimes_utimes os.chtimesUtimes
function chtimes_utimes(atime: time::Time, mtime: time::Time) -> [syscall::Timespec; 2] {
    let mutable utimes: [syscall::Timespec; 2] = ([syscall::Timespec; 2])::zero()
    let set = function(i: integer, t: time::Time) {
        if t.is_zero() {
            utimes[i] = syscall::Timespec { sec: UTIME_OMIT, nsec: UTIME_OMIT }
        } else {
            utimes[i] = syscall::nsec_to_timespec(t.unix_nano())
        }
    }
    set(0, atime)
    set(1, mtime)
    return utimes
}

// File.chdir changes the current working directory to the file,
// which must be a directory.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).chdir() -> Error {
    {
        let err = f.check_valid("chdir")
        if err != nil {
            return err
        }
    }
    {
        let e = f.file.pfd.fchdir()
        if e != nil {
            return f.wrap_err("chdir", e)
        }
    }
    {
        let log = testlog::logger()
        if log != nil {
            let (wd, err) = getwd()
            if err == nil {
                log.chdir(wd)
            }
        }
    }
    return nil
}

// File.set_deadline_inner sets the read and write deadline.
function (mutable f: &File).set_deadline_inner(t: time::Time) -> Error {
    {
        let err = f.check_valid("SetDeadline")
        if err != nil {
            return err
        }
    }
    return f.file.pfd.set_deadline(t)
}

// File.set_read_deadline_inner sets the read deadline.
function (mutable f: &File).set_read_deadline_inner(t: time::Time) -> Error {
    {
        let err = f.check_valid("SetReadDeadline")
        if err != nil {
            return err
        }
    }
    return f.file.pfd.set_read_deadline(t)
}

// File.set_write_deadline_inner sets the write deadline.
function (mutable f: &File).set_write_deadline_inner(t: time::Time) -> Error {
    {
        let err = f.check_valid("SetWriteDeadline")
        if err != nil {
            return err
        }
    }
    return f.file.pfd.set_write_deadline(t)
}

// File.check_valid checks whether f is valid for use.
// If not, it returns an appropriate error, perhaps incorporating the operation name op.
function (f: &File).check_valid(op: string) -> Error {
    if f == nil {
        return err_invalid
    }
    return nil
}

//go:linkname ignoring_eintr os.ignoringEINTR
// ignoring_eintr makes a function call and repeats it if it returns an
// EINTR error. This appears to be required even though we install all
// signal handlers with SA_RESTART: see #22838, #38033, #38836, #40846.
// Also #20400 and #36644 are issues in which a signal handler is
// installed without setting SA_RESTART. None of these are the common case,
// but there are enough of them that it seems that we can't avoid
// an EINTR loop.
function ignoring_eintr(fn: () -> Error) -> Error {
    loop {
        let err = fn()
        if err != syscall::EINTR {
            return err
        }
    }
}

// ignoring_eintr2 is ignoringEINTR, but returning an additional value.
function ignoring_eintr2<T>(fn: () -> (T, Error)) -> (T, Error) {
    loop {
        let (v, err) = fn()
        if err != syscall::EINTR {
            return (v, err)
        }
    }
}
