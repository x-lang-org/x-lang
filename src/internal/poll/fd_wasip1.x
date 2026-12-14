// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_wasip1.go
module poll

import internal.byteorder
import sync.atomic
import syscall
import unsafe

export struct SysFile {
    export ref_count_ptr: &int32,
    export ref_count: int32,
    export filetype: uint32,
    export dircookie: uint64,
    export path: string,
}

function (mutable s: &SysFile).init() {
    if s.ref_count_ptr == nil {
        s.ref_count = 1
        s.ref_count_ptr = &s.ref_count
    }
}

function (s: &SysFile).ref() -> SysFile {
    atomic::add_int32(s.ref_count_ptr, +1)
    return SysFile { ref_count_ptr: s.ref_count_ptr }
}

function (s: &SysFile).destroy(fd: integer) -> Error {
    if s.ref_count_ptr != nil and atomic::add_int32(s.ref_count_ptr, -1) > 0 {
        return nil
    }
    return close_func(fd)
}

// FD.copy creates a copy of the FD.
// The FD instance points to the same underlying file descriptor. The file
// descriptor isn't closed until all FD instances that refer to it have been
// closed/destroyed.
export function (mutable fd: &FD).copy() -> FD {
    return FD {
        sysfd: fd.sysfd,
        sys_file: fd.sys_file.ref(),
        is_stream: fd.is_stream,
        zero_read_is_eof: fd.zero_read_is_eof,
        is_blocking: fd.is_blocking,
        is_file: fd.is_file,
    }
}

//go:linkname dup_close_on_exec_old internal/poll.dupCloseOnExecOld
// dup_close_on_exec_old always errors on wasip1 because there is no mechanism to
// duplicate file descriptors.
function dup_close_on_exec_old(fd: integer) -> (integer, string, Error) {
    return (-1, "dup", syscall::ENOSYS)
}

// FD.fchdir wraps syscall.Fchdir.
export function (mutable fd: &FD).fchdir() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::chdir(fd.sys_file.path)
}

// FD.read_dir wraps syscall.ReadDir.
// We treat this like an ordinary system call rather than a call
// that tries to fill the buffer.
export function (mutable fd: &FD).read_dir(buf: [byte], cookie: syscall::Dircookie) -> (integer, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    loop {
        let (mutable n, mutable err) = syscall::read_dir(fd.sysfd, buf, cookie)
        if err != nil {
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        return (n, err)
    }
}

export function (mutable fd: &FD).read_dirent(buf: [byte]) -> (integer, Error) {
    let (n, err) = fd.read_dir(buf, fd.sys_file.dircookie)
    if err != nil {
        return (0, err)
    }
    if n <= 0 {
        return (n, nil)
    }
    let mutable b = buf[..<n]
    while b.length() > 0 {
        let (next, mutable ok) = dirent_next(b)
        if not ok {
            break
        }
        let mutable size: uint64 = 0
        (size, ok) = dirent_reclen(b)
        if not ok {
            break
        }
        if size > b.length() as uint64 {
            break
        }
        fd.sys_file.dircookie = next as syscall::Dircookie
        b = b[size..]
    }
    return (n - b.length(), nil)
}

// FD.seek wraps syscall.Seek.
export function (mutable fd: &FD).seek(offset: int64, whence: integer) -> (int64, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    let mutable file_type = atomic::load_uint32(&fd.sys_file.filetype) as syscall::Filetype
    if file_type == syscall::FILETYPE_UNKNOWN {
        let mutable stat = syscall::Stat_t {}
        {
            let err = fd.fstat(&stat)
            if err != nil {
                return (0, err)
            }
        }
        file_type = stat.filetype
        atomic::store_uint32(&fd.sys_file.filetype, file_type as uint32)
    }
    if file_type == syscall::FILETYPE_DIRECTORY {
        if offset == 0 and whence == 0 {
            fd.sys_file.dircookie = 0
            return (0, nil)
        } else {
            return (0, syscall::EINVAL)
        }
    }
    return syscall::seek(fd.sysfd, offset, whence)
}

// https://github.com/WebAssembly/WASI/blob/main/legacy/preview1/docs.md#-dirent-record
const SIZE_OF_DIRENT = 24

//go:linkname dirent_reclen internal/poll.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    let (namelen, ok) = dirent_namlen(buf)
    return (SIZE_OF_DIRENT + namelen, ok)
}

//go:linkname dirent_namlen internal/poll.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.namlen), unsafe::sizeof(syscall::Dirent {}.namlen))
}

//go:linkname dirent_next internal/poll.direntNext
function dirent_next(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.next), unsafe::sizeof(syscall::Dirent {}.next))
}

//go:linkname read_int internal/poll.readInt
// read_int returns the size-bytes unsigned integer in native byte order at offset off.
function read_int(b: [byte], off: uintptr, size: uintptr) -> (uint64, boolean) {
    if b.length() < (off + size) as integer {
        return (0, false)
    }
    return (read_int_le(b[off..], size), true)
}

//go:linkname read_int_le internal/poll.readIntLE
function read_int_le(b: [byte], size: uintptr) -> uint64 {
    when size is {
        1 => {
            return b[0] as uint64
        }
        2 => {
            return byteorder::le_uint16(b) as uint64
        }
        4 => {
            return byteorder::le_uint32(b) as uint64
        }
        8 => {
            return byteorder::le_uint64(b) as uint64
        }
        _ => {
            panic("internal/poll: readInt with unsupported size")
        }
    }
}
