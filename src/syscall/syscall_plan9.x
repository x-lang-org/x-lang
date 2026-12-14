// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Plan 9 system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// Translated from go1.27.5 src/syscall/syscall_plan9.go
module syscall

import errors
import internal.oserror
import internal.strconv
import runtime
import unsafe

export const IMPLEMENTS_GETWD = true

const BIT_SIZE16 = 2

// Errno is not used with GOOS plan9.
// It exists because because the Go 1 API contract
// (api/go1.txt's "pkg syscall, type Errno uintptr")
// says it exists, and so code in the ecosystem often
// assume it exists. This lets portable code be written
// without build-tagged files, using runtime.GOOS checks instead.
export type Errno = uintptr

export function (e: Errno).error() -> string {
    return "errno " + strconv::itoa(e as integer)
}

export function (e: Errno).temporary() -> boolean {
    return false
}

export function (e: Errno).timeout() -> boolean {
    return false
}

// ErrorString implements Error's String method by returning itself.
// ErrorString values can be tested against error values using `errors::is`.
// For example:
// _, _, err := syscall.Syscall(...)
// if errors.Is(err, fs.ErrNotExist) ...
export type ErrorString = string

export function (e: ErrorString).error() -> string {
    return e as string
}

//go:linkname new_error syscall.NewError
// new_error converts s to an ErrorString, which satisfies the Error interface.
export function new_error(s: string) -> Error {
    return s as ErrorString
}

export function (e: ErrorString).is(target: Error) -> boolean {
    when target is {
        oserror::err_permission => {
            return check_err_message_content(e, "permission denied")
        }
        oserror::err_exist => {
            return check_err_message_content(e, "exists", "is a directory")
        }
        oserror::err_not_exist => {
            return check_err_message_content(e, "does not exist", "not found", "has been removed", "no parent")
        }
        errors::err_unsupported => {
            return check_err_message_content(e, "not supported")
        }
    }
    return false
}

//go:linkname check_err_message_content syscall.checkErrMessageContent
// check_err_message_content checks if err message contains one of msgs.
function check_err_message_content(e: ErrorString, msgs: [string]...) -> boolean {
    for msg in msgs {
        if contains(e as string, msg) {
            return true
        }
    }
    return false
}

// contains is a local version of strings.Contains. It knows sep.length() > 1.
function contains(s: string, sep: string) -> boolean {
    let n = sep.length()
    let c = sep[0]
    {
        let mutable i = 0
        while i + n <= s.length() {
            if s[i] == c and s[i..<i + n] == sep {
                return true
            }
            i += 1
        }
    }
    return false
}

export function (e: ErrorString).temporary() -> boolean {
    return e == eintr or e == emfile or e.timeout()
}

export function (e: ErrorString).timeout() -> boolean {
    return e == ebusy or e == etimedout
}

let mutable emptystring: string

// A Note is a string describing a process note.
// It implements the os.Signal interface.
export type Note = string

export function (n: Note).signal() {
}

export function (n: Note).string() -> string {
    return n as string
}

//go:linkname stdin syscall.Stdin
export let mutable stdin = 0

//go:linkname stdout syscall.Stdout
export let mutable stdout = 1

//go:linkname stderr syscall.Stderr
export let mutable stderr = 2

//go:linkname socket_disable_i_pv6 syscall.SocketDisableIPv6
// For testing: clients can set this flag to force
// creation of IPv6 sockets to return `eafnosupport`.
export let mutable socket_disable_i_pv6: boolean

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, ErrorString)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, ErrorString)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr)

//go:nosplit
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
    for i in 0..<s.length() {
        if s[i] == 0 {
            return s[0..<i] as string
        }
    }
    return s as string
}

function errstr() -> string {
    let mutable buf: [byte; ERRMAX] = ([byte; 128])::zero()
    raw_syscall(SYS_ERRSTR, (&buf[0]) as unsafe::Pointer as uintptr, buf.length() as uintptr, 0)
    buf[buf.length() - 1] = 0
    return cstring(buf[..])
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

//go:linkname getpid syscall.Getpid
export function getpid() -> integer {
    let (n, _) = readnum("#c/pid")
    return n as integer
}

//go:linkname getppid syscall.Getppid
export function getppid() -> integer {
    let (n, _) = readnum("#c/ppid")
    return n as integer
}

//go:linkname read syscall.Read
export function read(fd: integer, p: [byte]) -> (integer, Error) {
    return pread(fd, p, -1)
}

//go:linkname write syscall.Write
export function write(fd: integer, p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if FAKETIME and (fd == 1 or fd == 2) {
        n = faketime_write(fd, p)
        if n < 0 {
            return (0, "error" as ErrorString)
        }
        return (n, nil)
    }
    return pwrite(fd, p, -1)
}

//go:linkname io_sync syscall.ioSync
let mutable io_sync: int64

//go:linkname fd2path syscall.Fd2path
export function fd2path(fd: integer) -> (string, Error) {
    let buf: [byte; 512] = ([byte; 512])::zero()
    let e = fd2path_inner(fd, buf[..])
    if e != nil {
        return ("", e)
    }
    return (cstring(buf[..]), nil)
}

//go:linkname pipe syscall.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return new_error("bad arg in system call")
    }
    let mutable pp: [int32; 2] = ([int32; 2])::zero()
    err = pipe_inner(&pp)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
// Accessed via assembly from x/sys/plan9.
//go:linkname seek_inner syscall.seek
extern function seek_inner(placeholder: uintptr, fd: integer, offset: int64, whence: integer) -> (int64, string)

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: int64 = 0
    let mutable err: Error = nil
    let mutable e: string = ""
    (newoffset, e) = seek_inner(0, fd, offset, whence)
    if newoffset == -1 {
        err = new_error(e)
    }
    return (newoffset, err)
}

//go:linkname mkdir syscall.Mkdir
export function mkdir(path: string, mode: uint32) -> Error {
    let mutable err: Error = nil
    let statbuf = ([byte])::with_length(BIT_SIZE16)
    let mutable n = path.length()
    while n > 1 and path[n - 1] == '/' {
        n -= 1
    }
    (_, err) = stat(path[0..<n], statbuf)
    if err == nil {
        return eexist
    }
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

//go:linkname await_val syscall.Await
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
        return new_error("invalid wait message")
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

//go:linkname unmount syscall.Unmount
export function unmount(name: string, old: string) -> Error {
    let mutable err: Error = nil
    if fixwd_inner(name, old) {
        defer runtime::unlock_os_thread()
    }
    let mutable oldp: &byte = nil
    (oldp, err) = byte_ptr_from_string(old)
    if err != nil {
        return err
    }
    let oldptr = oldp as unsafe::Pointer as uintptr
    let mutable r0: uintptr = 0
    let mutable e: ErrorString = ""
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

//go:linkname fchdir syscall.Fchdir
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

//go:linkname nsec_to_timeval syscall.NsecToTimeval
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

//go:linkname gettimeofday syscall.Gettimeofday
export function gettimeofday(mutable tv: &Timeval) -> Error {
    let nsec_1 = nsec()
    *tv = nsec_to_timeval(nsec_1)
    return nil
}

//go:linkname getegid syscall.Getegid
export function getegid() -> integer {
    return -1
}

//go:linkname geteuid syscall.Geteuid
export function geteuid() -> integer {
    return -1
}

//go:linkname getgid syscall.Getgid
export function getgid() -> integer {
    return -1
}

//go:linkname getuid syscall.Getuid
export function getuid() -> integer {
    return -1
}

//go:linkname getgroups syscall.Getgroups
export function getgroups() -> ([integer], Error) {
    return (([integer])::with_length(0), nil)
}

//go:linkname open syscall.Open
export function open(path: string, mode: integer) -> (integer, Error) {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    return open_inner(path, mode)
}

//go:linkname create syscall.Create
export function create(path: string, mode: integer, perm: uint32) -> (integer, Error) {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    return create_inner(path, mode, perm)
}

//go:linkname remove syscall.Remove
export function remove(path: string) -> Error {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    return remove_inner(path)
}

//go:linkname stat syscall.Stat
export function stat(path: string, edir: [byte]) -> (integer, Error) {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    return stat_inner(path, edir)
}

//go:linkname bind syscall.Bind
export function bind(name: string, old: string, flag: integer) -> Error {
    if fixwd_inner(name, old) {
        defer runtime::unlock_os_thread()
    }
    return bind_inner(name, old, flag)
}

//go:linkname mount syscall.Mount
export function mount(fd: integer, afd: integer, old: string, flag: integer, aname: string) -> Error {
    if fixwd_inner(old) {
        defer runtime::unlock_os_thread()
    }
    return mount_inner(fd, afd, old, flag, aname)
}

//go:linkname wstat syscall.Wstat
export function wstat(path: string, edir: [byte]) -> Error {
    if fixwd_inner(path) {
        defer runtime::unlock_os_thread()
    }
    return wstat_inner(path, edir)
}

//go:linkname syscall syscall.Syscall
//go:linkname syscall6 syscall.Syscall6
//go:linkname raw_syscall syscall.RawSyscall
//go:linkname raw_syscall6 syscall.RawSyscall6
