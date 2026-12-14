// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Plan 9 system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/syscall_plan9.go
module plan9

import bytes
import syscall as syscall_pkg
import unsafe

// A Note is a string describing a process note.
// It implements the os.Signal interface.
export alias Note = syscall_pkg::Note

//go:linkname stdin golang.org/x/sys/plan9.Stdin
export let mutable stdin = 0

//go:linkname stdout golang.org/x/sys/plan9.Stdout
export let mutable stdout = 1

//go:linkname stderr golang.org/x/sys/plan9.Stderr
export let mutable stderr = 2

//go:linkname socket_disable_i_pv6 golang.org/x/sys/plan9.SocketDisableIPv6
// For testing: clients can set this flag to force
// creation of IPv6 sockets to return EAFNOSUPPORT.
export let mutable socket_disable_i_pv6: boolean

//go:linkname syscall golang.org/x/sys/plan9.Syscall
export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::ErrorString)

//go:linkname syscall6 golang.org/x/sys/plan9.Syscall6
export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::ErrorString)

//go:linkname raw_syscall golang.org/x/sys/plan9.RawSyscall
export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr)

//go:linkname raw_syscall6 golang.org/x/sys/plan9.RawSyscall6
export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr)

function atoi(b: [byte]) -> uint {
    let mutable n: uint = 0
    n = 0
    {
        let mutable i = 0
        while i < b.length() {
            n = n * 10 + ((b[i] - '0') as uint)
            i += 1
        }
    }
    return n
}

function cstring(s: [byte]) -> string {
    let mutable i = bytes::index_byte(s, 0)
    if i == -1 {
        i = s.length()
    }
    return s[..<i] as string
}

function errstr() -> string {
    let mutable buf: [byte; ERRMAX] = ([byte; 128])::zero()
    raw_syscall(SYS_ERRSTR, (&buf[0]) as unsafe::Pointer as uintptr, buf.length() as uintptr, 0)
    buf[buf.length() - 1] = 0
    return cstring(buf[..])
}

//go:linkname exit_inner golang.org/x/sys/plan9.exit
// Implemented in assembly to import from runtime.
extern function exit_inner(code: integer)

//go:linkname exit golang.org/x/sys/plan9.Exit
export function exit(code: integer) {
    exit_inner(code)
}

function readnum(path: string) -> (uint, Error) {
    let b: [byte; 12] = ([byte; 12])::zero()
    let (fd, mutable e) = open(path, O_RDONLY)
    if e != nil {
        return (0, e)
    }
    defer close(fd)
    let mutable n: integer = 0
    (n, e) = pread(fd, b[..], 0)
    if e != nil {
        return (0, e)
    }
    let mutable m = 0
    while m < n and b[m] == ' ' {
        m += 1
    }
    return (atoi(b[m..<n - 1]), nil)
}

//go:linkname getpid golang.org/x/sys/plan9.Getpid
export function getpid() -> integer {
    let (n, _) = readnum("#c/pid")
    return n as integer
}

//go:linkname getppid golang.org/x/sys/plan9.Getppid
export function getppid() -> integer {
    let (n, _) = readnum("#c/ppid")
    return n as integer
}

//go:linkname read golang.org/x/sys/plan9.Read
export function read(fd: integer, p: [byte]) -> (integer, Error) {
    return pread(fd, p, -1)
}

//go:linkname write golang.org/x/sys/plan9.Write
export function write(fd: integer, p: [byte]) -> (integer, Error) {
    return pwrite(fd, p, -1)
}

//go:linkname io_sync golang.org/x/sys/plan9.ioSync
let mutable io_sync: int64

//go:linkname fd2path golang.org/x/sys/plan9.Fd2path
export function fd2path(fd: integer) -> (string, Error) {
    let buf: [byte; 512] = ([byte; 512])::zero()
    let e = fd2path_inner(fd, buf[..])
    if e != nil {
        return ("", e)
    }
    return (cstring(buf[..]), nil)
}

//go:linkname pipe golang.org/x/sys/plan9.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return "bad arg in system call" as syscall_pkg::ErrorString
    }
    let mutable pp: [int32; 2] = ([int32; 2])::zero()
    err = pipe_inner(&pp)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

//go:linkname seek_inner golang.org/x/sys/plan9.seek
// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
extern function seek_inner(placeholder: uintptr, fd: integer, offset: int64, whence: integer) -> (int64, string)

//go:linkname seek golang.org/x/sys/plan9.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: int64 = 0
    let mutable err: Error = nil
    let mutable e: string = ""
    (newoffset, e) = seek_inner(0, fd, offset, whence)
    if newoffset == -1 {
        err = e as syscall_pkg::ErrorString
    }
    return (newoffset, err)
}

//go:linkname mkdir golang.org/x/sys/plan9.Mkdir
export function mkdir(path: string, mode: uint32) -> Error {
    let mutable err: Error = nil
    let mutable fd: integer = 0
    (fd, err) = create(path, O_RDONLY, DMDIR | mode)
    if fd != -1 {
        close(fd)
    }
    return err
}

export struct Waitmsg {
    export pid: integer,
    export time: [uint32; 3],
    export msg: string,
}

export function (w: Waitmsg).exited() -> boolean {
    return true
}

export function (w: Waitmsg).signaled() -> boolean {
    return false
}

export function (w: Waitmsg).exit_status() -> integer {
    if w.msg.length() == 0 {
        return 0
    }
    return 1
}

//go:linkname await_val golang.org/x/sys/plan9.Await
export function await_val(mutable w: &Waitmsg) -> Error {
    let mutable err: Error = nil
    let buf: [byte; 512] = ([byte; 512])::zero()
    let mutable f: [[byte]; 5] = ([[byte]; 5])::zero()
    let mutable n: integer = 0
    (n, err) = await_val_inner(buf[..])
    if err != nil or w == nil {
        return err
    }
    let mutable nf = 0
    let mutable p = 0
    {
        let mutable i = 0
        while i < n and nf < f.length() - 1 {
            if buf[i] == ' ' {
                f[nf] = buf[p..<i]
                p = i + 1
                nf += 1
            }
            i += 1
        }
    }
    f[nf] = buf[p..]
    nf += 1
    if nf != f.length() {
        return "invalid wait message" as syscall_pkg::ErrorString
    }
    w.pid = atoi(f[0]) as integer
    w.time[0] = atoi(f[1]) as uint32
    w.time[1] = atoi(f[2]) as uint32
    w.time[2] = atoi(f[3]) as uint32
    w.msg = cstring(f[4])
    if w.msg == "''" {
        w.msg = ""
    }
    return err
}

//go:linkname unmount golang.org/x/sys/plan9.Unmount
export function unmount(name: string, old: string) -> Error {
    let mutable err: Error = nil
    fixwd()
    let mutable oldp: &byte = nil
    (oldp, err) = byte_ptr_from_string(old)
    if err != nil {
        return err
    }
    let oldptr = oldp as unsafe::Pointer as uintptr
    let mutable r0: uintptr = 0
    let mutable e: syscall_pkg::ErrorString = ""
    if name == "" {
        (r0, _, e) = syscall(SYS_UNMOUNT, zero, oldptr, 0)
    } else {
        let (namep, err) = byte_ptr_from_string(name)
        if err != nil {
            return err
        }
        (r0, _, e) = syscall(SYS_UNMOUNT, namep as unsafe::Pointer as uintptr, oldptr, 0)
    }
    if r0 as int32 == -1 {
        err = e
    }
    return err
}

//go:linkname fchdir golang.org/x/sys/plan9.Fchdir
export function fchdir(fd: integer) -> Error {
    let mutable err: Error = nil
    let mutable path: string = ""
    (path, err) = fd2path(fd)
    if err != nil {
        return err
    }
    return chdir(path)
}

export struct Timespec {
    export sec: int32,
    export nsec: int32,
}

export struct Timeval {
    export sec: int32,
    export usec: int32,
}

//go:linkname nsec_to_timeval golang.org/x/sys/plan9.NsecToTimeval
export function nsec_to_timeval(mutable nsec: int64) -> Timeval {
    let mutable tv = Timeval {}
    nsec += 999
    tv.usec = (nsec % 1e9 / 1e3) as int32
    tv.sec = (nsec / 1e9) as int32
    return tv
}

function nsec() -> int64 {
    let mutable scratch: int64 = 0
    let (r0, _, _) = syscall(SYS_NSEC, (&scratch) as unsafe::Pointer as uintptr, 0, 0)
    if r0 == 0 {
        return scratch
    }
    return r0 as int64
}

//go:linkname gettimeofday golang.org/x/sys/plan9.Gettimeofday
export function gettimeofday(mutable tv: &Timeval) -> Error {
    let nsec_1 = nsec()
    *tv = nsec_to_timeval(nsec_1)
    return nil
}

//go:linkname getpagesize golang.org/x/sys/plan9.Getpagesize
export function getpagesize() -> integer {
    return 0x1000
}

//go:linkname getegid golang.org/x/sys/plan9.Getegid
export function getegid() -> integer {
    return -1
}

//go:linkname geteuid golang.org/x/sys/plan9.Geteuid
export function geteuid() -> integer {
    return -1
}

//go:linkname getgid golang.org/x/sys/plan9.Getgid
export function getgid() -> integer {
    return -1
}

//go:linkname getuid golang.org/x/sys/plan9.Getuid
export function getuid() -> integer {
    return -1
}

//go:linkname getgroups golang.org/x/sys/plan9.Getgroups
export function getgroups() -> ([integer], Error) {
    return (([integer])::with_length(0), nil)
}

//go:linkname open golang.org/x/sys/plan9.Open
export function open(path: string, mode: integer) -> (integer, Error) {
    fixwd()
    return open_inner(path, mode)
}

//go:linkname create golang.org/x/sys/plan9.Create
export function create(path: string, mode: integer, perm: uint32) -> (integer, Error) {
    fixwd()
    return create_inner(path, mode, perm)
}

//go:linkname remove golang.org/x/sys/plan9.Remove
export function remove(path: string) -> Error {
    fixwd()
    return remove_inner(path)
}

//go:linkname stat golang.org/x/sys/plan9.Stat
export function stat(path: string, edir: [byte]) -> (integer, Error) {
    fixwd()
    return stat_inner(path, edir)
}

//go:linkname bind golang.org/x/sys/plan9.Bind
export function bind(name: string, old: string, flag: integer) -> Error {
    fixwd()
    return bind_inner(name, old, flag)
}

//go:linkname mount golang.org/x/sys/plan9.Mount
export function mount(fd: integer, afd: integer, old: string, flag: integer, aname: string) -> Error {
    fixwd()
    return mount_inner(fd, afd, old, flag, aname)
}

//go:linkname wstat golang.org/x/sys/plan9.Wstat
export function wstat(path: string, edir: [byte]) -> Error {
    fixwd()
    return wstat_inner(path, edir)
}
