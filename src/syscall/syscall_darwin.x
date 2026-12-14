// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Darwin system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// Translated from go1.27.5 src/syscall/syscall_darwin.go
module syscall

import internal.abi
import unsafe

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname dup_trampoline syscall.dupTrampoline
let dup_trampoline = abi::func_pcabi0(libc_dup2_trampoline)

export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 12],
    raw: RawSockaddrDatalink,
}

// Translate "kern.hostname" to []_C_int{0,1,2,3}.
function nametomib(name: string) -> ([C_int], Error) {
    let mib: [C_int] = nil
    let mutable err: Error = nil
    const SIZ = unsafe::sizeof(mib[0])
    let mutable buf: [C_int; CTL_MAXNAME + 2] = ([C_int; 14])::zero()
    let mutable n = (CTL_MAXNAME as uintptr) * SIZ
    let p = (&buf[0]) as unsafe::Pointer as &byte
    let mutable bytes: [byte] = nil
    (bytes, err) = byte_slice_from_string(name)
    if err != nil {
        return (nil, err)
    }
    {
        err = sysctl_inner([0, 3], p, &n, &bytes[0], name.length() as uintptr)
        if err != nil {
            return (nil, err)
        }
    }
    return (buf[0..<n / SIZ], nil)
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.ino), unsafe::sizeof(Dirent {}.ino))
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//go:linkname ptrace_attach syscall.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace(PT_ATTACH, pid, 0, 0)
}

//go:linkname ptrace_detach syscall.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace(PT_DETACH, pid, 0, 0)
}

//go:linkname pipe syscall.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let mutable q: [int32; 2] = ([int32; 2])::zero()
    err = pipe_inner(&q)
    if err == nil {
        p[0] = q[0] as integer
        p[1] = q[1] as integer
    }
    return err
}

//go:linkname getfsstat syscall.Getfsstat
export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p0: unsafe::Pointer = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        p0 = (&buf[0]) as unsafe::Pointer
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    let (r0, _, e1) = syscall_inner(abi::func_pcabi0(libc_getfsstat_trampoline), p0 as uintptr, bufsize, flags as uintptr)
    n = r0 as integer
    if e1 != 0 {
        err = e1
    }
    return (n, err)
}

extern function libc_getfsstat_trampoline()

//go:linkname kill syscall.Kill
export function kill(pid: integer, signum: Signal) -> Error {
    return kill_inner(pid, signum as integer, 1)
}

function init() {
    execve_libc = execve
}

function fdopendir(fd: integer) -> (uintptr, Error) {
    let mutable dir: uintptr = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall_ptr(abi::func_pcabi0(libc_fdopendir_trampoline), fd as uintptr, 0, 0)
    dir = r0
    if e1 != 0 {
        err = errno_err(e1)
    }
    return (dir, err)
}

extern function libc_fdopendir_trampoline()

function readlen(fd: integer, buf: &byte, nbuf: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall_inner(abi::func_pcabi0(libc_read_trampoline), fd as uintptr, buf as unsafe::Pointer as uintptr, nbuf as uintptr)
    n = r0 as integer
    if e1 != 0 {
        err = errno_err(e1)
    }
    return (n, err)
}

//go:linkname getdirentries syscall.Getdirentries
export function getdirentries(fd: integer, mutable buf: [byte], basep: &uintptr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable skip: int64 = 0
    (skip, err) = seek(fd, 0, 1)
    if err != nil {
        return (0, err)
    }
    let mutable fd2: integer = 0
    (fd2, err) = openat(fd, ".", O_RDONLY, 0)
    if err != nil {
        return (0, err)
    }
    let mutable d: uintptr = 0
    (d, err) = fdopendir(fd2)
    if err != nil {
        close(fd2)
        return (0, err)
    }
    defer closedir(d)
    let mutable cnt: int64 = 0
    loop {
        let mutable entry = Dirent {}
        let mutable entryp: &Dirent = nil
        let e = readdir_r(d, &entry, &entryp)
        if e != 0 {
            return (n, errno_err(e))
        }
        if entryp == nil {
            break
        }
        if skip > 0 {
            skip -= 1
            cnt += 1
            continue
        }
        let reclen = entry.reclen as integer
        if reclen > buf.length() {
            break
        }
        buf.copy_from(unsafe::slice((&entry) as unsafe::Pointer as &byte, reclen))
        buf = buf[reclen..]
        n += reclen
        cnt += 1
    }
    (_, err) = seek(fd, cnt, 0)
    if err != nil {
        return (n, err)
    }
    return (n, nil)
}

// errno return e if int32(r) is -1, else it returns 0.
//go:nosplit
//go:norace
function errno(r: uintptr, e: Errno) -> Errno {
    if r as int32 == -1 {
        return e
    }
    return 0
}

//go:linkname errno_x syscall.errnoX
// errno_x return e if r is -1, else it returns 0.
//go:nosplit
//go:norace
function errno_x(r: uintptr, e: Errno) -> Errno {
    if r == ~(0 as uintptr) {
        return e
    }
    return 0
}

//go:linkname errno_ptr syscall.errnoPtr
// errno_ptr return e if r is 0, else it returns 0.
//go:nosplit
//go:norace
function errno_ptr(r: uintptr, e: Errno) -> Errno {
    if r == 0 {
        return e
    }
    return 0
}

//go:linkname syscall_inner syscall.syscall
//go:nosplit
//go:uintptrkeepalive
function syscall_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = syscalln(fn, a1, a2, a3)
    return (r1, r2, errno(r1, err))
}

//go:linkname syscall_x syscall.syscallX
//go:nosplit
//go:uintptrkeepalive
function syscall_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = syscalln(fn, a1, a2, a3)
    return (r1, r2, errno_x(r1, err))
}

// syscall.syscall6 is meant for package syscall (and x/sys),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/tetratelabs/wazero
// See go.dev/issue/67401.
//go:linkname syscall6_inner syscall.syscall6
//go:nosplit
//go:uintptrkeepalive
function syscall6_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = syscalln(fn, a1, a2, a3, a4, a5, a6)
    return (r1, r2, errno(r1, err))
}

//go:linkname syscall6_x syscall.syscall6X
//go:nosplit
//go:uintptrkeepalive
function syscall6_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = syscalln(fn, a1, a2, a3, a4, a5, a6)
    return (r1, r2, errno_x(r1, err))
}

// syscall9_inner is used in [internal/syscall/unix].
//go:linkname syscall9_inner syscall.syscall9
//go:nosplit
//go:uintptrkeepalive
function syscall9_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = syscalln(fn, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    return (r1, r2, errno(r1, err))
}

//go:linkname raw_syscall_inner syscall.rawSyscall
//go:nosplit
//go:norace
//go:uintptrkeepalive
function raw_syscall_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = rawsyscalln(fn, a1, a2, a3)
    return (r1, r2, errno(r1, err))
}

//go:linkname raw_syscall6_inner syscall.rawSyscall6
//go:nosplit
//go:norace
//go:uintptrkeepalive
function raw_syscall6_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = rawsyscalln(fn, a1, a2, a3, a4, a5, a6)
    return (r1, r2, errno(r1, err))
}

//go:linkname raw_syscall9 syscall.rawSyscall9
//go:nosplit
//go:norace
//go:uintptrkeepalive
function raw_syscall9(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    (r1, r2, err) = rawsyscalln(fn, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    return (r1, r2, errno(r1, err))
}

//go:linkname syscall_ptr syscall.syscallPtr
//go:nosplit
//go:uintptrkeepalive
function syscall_ptr(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable e1: Errno = 0
    (r1, r2, e1) = syscalln(fn, a1, a2, a3)
    return (r1, r2, errno_ptr(r1, e1))
}

//go:noescape
extern function syscalln(fn: uintptr, args: [uintptr]...) -> (uintptr, uintptr, Errno)

//go:noescape
extern function rawsyscalln(fn: uintptr, args: [uintptr]...) -> (uintptr, uintptr, Errno)

//go:cgo_import_dynamic libc_getfsstat getfsstat "/usr/lib/libSystem.B.dylib"
//go:linkname utimensat syscall.utimensat
//go:cgo_import_dynamic libc_fdopendir fdopendir "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_error __error "/usr/lib/libSystem.B.dylib"
