// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/syscall_js.go
module syscall

import errors as errorspkg
import internal.oserror
import internal.strconv
import sync
import unsafe

const DIRENT_SIZE = 8 + 8 + 2 + 256

export struct Dirent {
    export reclen: uint16,
    export name: [byte; 256],
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return (1, true)
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    let (reclen, ok) = dirent_reclen(buf)
    if not ok {
        return (0, false)
    }
    return (reclen - (unsafe::offsetof(Dirent {}.name) as uint64), true)
}

export const PATH_MAX = 256

// An Errno is an unsigned number describing an error condition.
// It implements the error interface. The zero Errno is by convention
// a non-error, so code to convert from Errno to error should use:
// err = nil
// if errno != 0 {
// err = errno
// }
// Errno values can be tested against error values using `errorspkg::is`.
// For example:
// _, _, err := syscall.Syscall(...)
// if errors.Is(err, fs.ErrNotExist) ...
export type Errno = uintptr

export function (e: Errno).error() -> string {
    if 0 <= e as integer and e as integer < errorstr.length() {
        let s = errorstr[e]
        if s != "" {
            return s
        }
    }
    return "errno " + strconv::itoa(e as integer)
}

export function (e: Errno).is(target: Error) -> boolean {
    when target is {
        oserror::err_permission => {
            return e == EACCES or e == EPERM
        }
        oserror::err_exist => {
            return e == EEXIST or e == ENOTEMPTY
        }
        oserror::err_not_exist => {
            return e == ENOENT
        }
        errorspkg::err_unsupported => {
            return e == ENOSYS or e == ENOTSUP or e == EOPNOTSUPP
        }
    }
    return false
}

export function (e: Errno).temporary() -> boolean {
    return e == EINTR or e == EMFILE or e.timeout()
}

export function (e: Errno).timeout() -> boolean {
    return e == EAGAIN or e == EWOULDBLOCK or e == ETIMEDOUT
}

// A Signal is a number describing a process signal.
// It implements the [os.Signal] interface.
export type Signal = integer

export const SIGCHLD: Signal = 1

export const SIGINT: Signal = 2

export const SIGKILL: Signal = 3

export const SIGTRAP: Signal = 4

export const SIGQUIT: Signal = 5

export const SIGTERM: Signal = 6

export function (s: Signal).signal() {
}

export function (s: Signal).string() -> string {
    if 0 <= s and s as integer < signals.length() {
        let str = signals[s]
        if str != "" {
            return str
        }
    }
    return "signal " + strconv::itoa(s as integer)
}

let signals = ([string; 0])::zero()

export const STDIN = 0

export const STDOUT = 1

export const STDERR = 2

export const O_RDONLY = 0

export const O_WRONLY = 1

export const O_RDWR = 2

export const O_CREAT = 0o100

export const O_CREATE = O_CREAT

export const O_TRUNC = 0o1000

export const O_APPEND = 0o2000

export const O_EXCL = 0o200

export const O_SYNC = 0o10000

export const O_DIRECTORY = 0o20000

export const O_CLOEXEC = 0

export const F_DUPFD = 0

export const F_GETFD = 1

export const F_SETFD = 2

export const F_GETFL = 3

export const F_SETFL = 4

export const F_GETOWN = 5

export const F_SETOWN = 6

export const F_GETLK = 7

export const F_SETLK = 8

export const F_SETLKW = 9

export const F_RGETLK = 10

export const F_RSETLK = 11

export const F_CNVT = 12

export const F_RSETLKW = 13

export const F_RDLCK = 1

export const F_WRLCK = 2

export const F_UNLCK = 3

export const F_UNLKSYS = 4

export const S_IFMT = 0o000370000

export const S_IFSHM_SYSV = 0o000300000

export const S_IFSEMA = 0o000270000

export const S_IFCOND = 0o000260000

export const S_IFMUTEX = 0o000250000

export const S_IFSHM = 0o000240000

export const S_IFBOUNDSOCK = 0o000230000

export const S_IFSOCKADDR = 0o000220000

export const S_IFDSOCK = 0o000210000

export const S_IFSOCK = 0o000140000

export const S_IFLNK = 0o000120000

export const S_IFREG = 0o000100000

export const S_IFBLK = 0o000060000

export const S_IFDIR = 0o000040000

export const S_IFCHR = 0o000020000

export const S_IFIFO = 0o000010000

export const S_UNSUP = 0o000370000

export const S_ISUID = 0o004000

export const S_ISGID = 0o002000

export const S_ISVTX = 0o001000

export const S_IREAD = 0o400

export const S_IWRITE = 0o200

export const S_IEXEC = 0o100

export const S_IRWXU = 0o700

export const S_IRUSR = 0o400

export const S_IWUSR = 0o200

export const S_IXUSR = 0o100

export const S_IRWXG = 0o70

export const S_IRGRP = 0o40

export const S_IWGRP = 0o20

export const S_IXGRP = 0o10

export const S_IRWXO = 0o7

export const S_IROTH = 0o4

export const S_IWOTH = 0o2

export const S_IXOTH = 0o1

export struct Stat_t {
    export dev: int64,
    export ino: uint64,
    export mode: uint32,
    export nlink: uint32,
    export uid: uint32,
    export gid: uint32,
    export rdev: int64,
    export size: int64,
    export blksize: int32,
    export blocks: int32,
    export atime: int64,
    export atime_nsec: int64,
    export mtime: int64,
    export mtime_nsec: int64,
    export ctime: int64,
    export ctime_nsec: int64,
}

//go:linkname fork_lock syscall.ForkLock
export let mutable fork_lock: sync::RWMutex

export type WaitStatus = uint32

export function (w: WaitStatus).exited() -> boolean {
    return false
}

export function (w: WaitStatus).exit_status() -> integer {
    return 0
}

export function (w: WaitStatus).signaled() -> boolean {
    return false
}

export function (w: WaitStatus).signal() -> Signal {
    return 0
}

export function (w: WaitStatus).core_dump() -> boolean {
    return false
}

export function (w: WaitStatus).stopped() -> boolean {
    return false
}

export function (w: WaitStatus).continued() -> boolean {
    return false
}

export function (w: WaitStatus).stop_signal() -> Signal {
    return 0
}

export function (w: WaitStatus).trap_cause() -> integer {
    return 0
}

// XXX made up
export struct Rusage {
    export utime: Timeval,
    export stime: Timeval,
}

// XXX made up
export struct ProcAttr {
    export dir: string,
    export env: [string],
    export files: [uintptr],
    export sys: &SysProcAttr,
}

export struct SysProcAttr {}

//go:linkname syscall syscall.Syscall
export function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname syscall6 syscall.Syscall6
export function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname raw_syscall syscall.RawSyscall
export function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname raw_syscall6 syscall.RawSyscall6
export function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname sysctl syscall.Sysctl
export function sysctl(key: string) -> (string, Error) {
    if key == "kern.hostname" {
        return ("js", nil)
    }
    return ("", ENOSYS)
}

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    let mutable err: Error = nil
    let buf: [byte; PATH_MAX] = ([byte; 256])::zero()
    let mutable n: integer = 0
    (n, err) = getcwd(buf[0..])
    if err != nil {
        return ("", err)
    }
    return (buf[..<n] as string, nil)
}

//go:linkname getuid syscall.Getuid
export function getuid() -> integer {
    return js_process.call("getuid").int()
}

//go:linkname getgid syscall.Getgid
export function getgid() -> integer {
    return js_process.call("getgid").int()
}

//go:linkname geteuid syscall.Geteuid
export function geteuid() -> integer {
    return js_process.call("geteuid").int()
}

//go:linkname getegid syscall.Getegid
export function getegid() -> integer {
    return js_process.call("getegid").int()
}

//go:linkname getgroups syscall.Getgroups
export function getgroups() -> ([integer], Error) {
    let mutable groups: [integer] = nil
    let mutable err: Error = nil
    defer recover_err(&err)
    let array = js_process.call("getgroups")
    groups = ([integer])::with_length(array.length())
    for i in 0..<groups.length() {
        groups[i] = array.index(i).int()
    }
    return (groups, nil)
}

//go:linkname getpid syscall.Getpid
export function getpid() -> integer {
    return js_process.get("pid").int()
}

//go:linkname getppid syscall.Getppid
export function getppid() -> integer {
    return js_process.get("ppid").int()
}

//go:linkname umask syscall.Umask
export function umask(mask: integer) -> integer {
    return js_process.call("umask", mask).int()
}

//go:linkname gettimeofday syscall.Gettimeofday
export function gettimeofday(tv: &Timeval) -> Error {
    return ENOSYS
}

//go:linkname kill syscall.Kill
export function kill(pid: integer, signum: Signal) -> Error {
    return ENOSYS
}

//go:linkname sendfile syscall.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//go:linkname start_process syscall.StartProcess
export function start_process(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, uintptr, Error) {
    return (0, 0, ENOSYS)
}

//go:linkname wait4 syscall.Wait4
export function wait4(pid: integer, wstatus: &WaitStatus, options: integer, rusage: &Rusage) -> (integer, Error) {
    return (0, ENOSYS)
}

export struct Iovec {}

export struct Timespec {
    export sec: int64,
    export nsec: int64,
}

export struct Timeval {
    export sec: int64,
    export usec: int64,
}

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}
