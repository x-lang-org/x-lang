// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/syscall/syscall_wasip1.go
module syscall

import errors
import internal.oserror
import internal.strconv
import unsafe

export alias Dircookie = uint64

export alias Filetype = uint8

export const FILETYPE_UNKNOWN: Filetype = 0

export const FILETYPE_BLOCK_DEVICE: Filetype = 1

export const FILETYPE_CHARACTER_DEVICE: Filetype = 2

export const FILETYPE_DIRECTORY: Filetype = 3

export const FILETYPE_REGULAR_FILE: Filetype = 4

export const FILETYPE_SOCKET_DGRAM: Filetype = 5

export const FILETYPE_SOCKET_STREAM: Filetype = 6

export const FILETYPE_SYMBOLIC_LINK: Filetype = 7

export struct Dirent {
    export next: Dircookie,
    export ino: uint64,
    export namlen: uint32,
    export type: Filetype,
    export name: &byte,
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.ino), unsafe::sizeof(Dirent {}.ino))
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    let (namelen, ok) = dirent_namlen(buf)
    return (24 + namelen, ok)
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

// An Errno is an unsigned number describing an error condition.
// It implements the error interface. The zero Errno is by convention
// a non-error, so code to convert from Errno to error should use:
// var err = nil
// if errno != 0 {
// err = errno
// }
export type Errno = uint32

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
        errors::err_unsupported => {
            return e == ENOSYS
        }
    }
    return false
}

export function (e: Errno).temporary() -> boolean {
    return e == EINTR or e == EMFILE or e.timeout()
}

export function (e: Errno).timeout() -> boolean {
    return e == EAGAIN or e == ETIMEDOUT
}

// A Signal is a number describing a process signal.
// It implements the [os.Signal] interface.
export type Signal = uint8

export const SIGNONE: Signal = 0

export const SIGHUP: Signal = 1

export const SIGINT: Signal = 2

export const SIGQUIT: Signal = 3

export const SIGILL: Signal = 4

export const SIGTRAP: Signal = 5

export const SIGABRT: Signal = 6

export const SIGBUS: Signal = 7

export const SIGFPE: Signal = 8

export const SIGKILL: Signal = 9

export const SIGUSR1: Signal = 10

export const SIGSEGV: Signal = 11

export const SIGUSR2: Signal = 12

export const SIGPIPE: Signal = 13

export const SIGALRM: Signal = 14

export const SIGTERM: Signal = 15

export const SIGCHLD: Signal = 16

export const SIGCONT: Signal = 17

export const SIGSTOP: Signal = 18

export const SIGTSTP: Signal = 19

export const SIGTTIN: Signal = 20

export const SIGTTOU: Signal = 21

export const SIGURG: Signal = 22

export const SIGXCPU: Signal = 23

export const SIGXFSZ: Signal = 24

export const SIGVTARLM: Signal = 25

export const SIGPROF: Signal = 26

export const SIGWINCH: Signal = 27

export const SIGPOLL: Signal = 28

export const SIGPWR: Signal = 29

export const SIGSYS: Signal = 30

export function (s: Signal).signal() {
}

export function (s: Signal).string() -> string {
    when s is {
        SIGNONE => {
            return "no signal"
        }
        SIGHUP => {
            return "hangup"
        }
        SIGINT => {
            return "interrupt"
        }
        SIGQUIT => {
            return "quit"
        }
        SIGILL => {
            return "illegal instruction"
        }
        SIGTRAP => {
            return "trace/breakpoint trap"
        }
        SIGABRT => {
            return "abort"
        }
        SIGBUS => {
            return "bus error"
        }
        SIGFPE => {
            return "floating point exception"
        }
        SIGKILL => {
            return "killed"
        }
        SIGUSR1 => {
            return "user defined signal 1"
        }
        SIGSEGV => {
            return "segmentation fault"
        }
        SIGUSR2 => {
            return "user defined signal 2"
        }
        SIGPIPE => {
            return "broken pipe"
        }
        SIGALRM => {
            return "alarm clock"
        }
        SIGTERM => {
            return "terminated"
        }
        SIGCHLD => {
            return "child exited"
        }
        SIGCONT => {
            return "continued"
        }
        SIGSTOP => {
            return "stopped (signal)"
        }
        SIGTSTP => {
            return "stopped"
        }
        SIGTTIN => {
            return "stopped (tty input)"
        }
        SIGTTOU => {
            return "stopped (tty output)"
        }
        SIGURG => {
            return "urgent I/O condition"
        }
        SIGXCPU => {
            return "CPU time limit exceeded"
        }
        SIGXFSZ => {
            return "file size limit exceeded"
        }
        SIGVTARLM => {
            return "virtual timer expired"
        }
        SIGPROF => {
            return "profiling timer expired"
        }
        SIGWINCH => {
            return "window changed"
        }
        SIGPOLL => {
            return "I/O possible"
        }
        SIGPWR => {
            return "power failure"
        }
        SIGSYS => {
            return "bad system call"
        }
        _ => {
            return "signal " + strconv::itoa(s as integer)
        }
    }
}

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

export const O_NOFOLLOW = 0o400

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

// Rusage is a placeholder to allow compilation of the [os/exec] package
// because we need Go programs to be portable across platforms. WASI does
// not have a mechanism to spawn processes so there is no reason for an
// application to take a dependency on this type.
export struct Rusage {
    export utime: Timeval,
    export stime: Timeval,
}

// ProcAttr is a placeholder to allow compilation of the [os/exec] package
// because we need Go programs to be portable across platforms. WASI does
// not have a mechanism to spawn processes so there is no reason for an
// application to take a dependency on this type.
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
        return ("wasip1", nil)
    }
    return ("", ENOSYS)
}

//go:linkname getuid syscall.Getuid
export function getuid() -> integer {
    return 1
}

//go:linkname getgid syscall.Getgid
export function getgid() -> integer {
    return 1
}

//go:linkname geteuid syscall.Geteuid
export function geteuid() -> integer {
    return 1
}

//go:linkname getegid syscall.Getegid
export function getegid() -> integer {
    return 1
}

//go:linkname getgroups syscall.Getgroups
export function getgroups() -> ([integer], Error) {
    return ([1], nil)
}

//go:linkname getpid syscall.Getpid
export function getpid() -> integer {
    return 3
}

//go:linkname getppid syscall.Getppid
export function getppid() -> integer {
    return 2
}

//go:linkname gettimeofday syscall.Gettimeofday
export function gettimeofday(mutable tv: &Timeval) -> Error {
    let mutable time: Timestamp = 0
    {
        let errno = clock_time_get(CLOCK_REALTIME, 1e3, &time)
        if errno != 0 {
            return errno
        }
    }
    tv.set_timestamp(time)
    return nil
}

//go:linkname kill syscall.Kill
export function kill(pid: integer, signum: Signal) -> Error {
    if pid > 0 and pid != getpid() {
        return ESRCH
    }
    proc_exit(128 + (signum as int32))
    return nil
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

//go:linkname umask syscall.Umask
export function umask(mask: integer) -> integer {
    return 0
}

export struct Timespec {
    export sec: int64,
    export nsec: int64,
}

function (ts: &Timespec).timestamp() -> Timestamp {
    return ((ts.sec * 1e9) as Timestamp) + (ts.nsec as Timestamp)
}

function (mutable ts: &Timespec).set_timestamp(t: Timestamp) {
    ts.sec = (t / 1e9) as int64
    ts.nsec = (t % 1e9) as int64
}

export struct Timeval {
    export sec: int64,
    export usec: int64,
}

function (tv: &Timeval).timestamp() -> Timestamp {
    return ((tv.sec * 1e9) as Timestamp) + ((tv.usec * 1e3) as Timestamp)
}

function (mutable tv: &Timeval).set_timestamp(t: Timestamp) {
    tv.sec = (t / 1e9) as int64
    tv.usec = (t % 1e9 / 1e3) as int64
}

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

alias Clockid = uint32

const CLOCK_REALTIME: Clockid = 0

const CLOCK_MONOTONIC: Clockid = 1

const CLOCK_PROCESS_CPU_TIME_ID: Clockid = 2

const CLOCK_THREAD_CPU_TIME_ID: Clockid = 3

//go:wasmimport wasi_snapshot_preview1 clock_time_get
//go:noescape
extern function clock_time_get(id: Clockid, precision: Timestamp, time: &Timestamp) -> Errno

//go:linkname set_nonblock syscall.SetNonblock
export function set_nonblock(fd: integer, nonblocking: boolean) -> Error {
    let (mutable flags, err) = fd_fdstat_get_flags(fd)
    if err != nil {
        return err
    }
    if nonblocking {
        flags |= FDFLAG_NONBLOCK
    } else {
        flags &= ~(FDFLAG_NONBLOCK as uint32)
    }
    let errno = fd_fdstat_set_flags(fd as int32, flags)
    return errno_err(errno)
}

export struct Rlimit {
    export cur: uint64,
    export max: uint64,
}

export const RLIMIT_NOFILE = 0

//go:linkname getrlimit syscall.Getrlimit
export function getrlimit(which: integer, lim: &Rlimit) -> Error {
    return ENOSYS
}
