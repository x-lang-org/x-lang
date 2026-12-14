// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix
// Fork, exec, wait, etc.

// Translated from go1.27.5 src/syscall/exec_unix.go
module syscall

import errors as errorspkg
import internal.bytealg
import runtime
import sync as sync_pkg
import unsafe

//go:linkname fork_lock syscall.ForkLock
// fork_lock is used to synchronize creation of new file descriptors
// with fork.
// We want the child in a fork/exec sequence to inherit only the
// file descriptors we intend. To do that, we mark all file
// descriptors close-on-exec and then, in the child, explicitly
// unmark the ones we want the exec'ed program to keep.
// Unix doesn't make this easy: there is, in general, no way to
// allocate a new file descriptor close-on-exec. Instead you
// have to allocate the descriptor and then mark it close-on-exec.
// If a fork happens between those two events, the child's exec
// will inherit an unwanted file descriptor.
// This lock solves that race: the create new fd/mark close-on-exec
// operation is done holding ForkLock for reading, and the fork itself
// is done holding ForkLock for writing. At least, that's the idea.
// There are some complications.
// Some system calls that create new file descriptors can block
// for arbitrarily long times: open on a hung NFS server or named
// pipe, accept on a socket, and so on. We can't reasonably grab
// the lock across those operations.
// It is worse to inherit some file descriptors than others.
// If a non-malicious child accidentally inherits an open ordinary file,
// that's not a big deal. On the other hand, if a long-lived child
// accidentally inherits the write end of a pipe, then the reader
// of that pipe will not see EOF until that child exits, potentially
// causing the parent program to hang. This is a common problem
// in threaded C programs that use popen.
// Luckily, the file descriptors that are most important not to
// inherit are not the ones that can take an arbitrarily long time
// to create: pipe returns instantly, and the net package uses
// non-blocking I/O to accept on a listening socket.
// The rules for which file descriptor-creating operations use the
// ForkLock are as follows:
// - `pipe`. Use pipe2 if available. Otherwise, does not block,
// so use ForkLock.
// - `socket`. Use SOCK_CLOEXEC if available. Otherwise, does not
// block, so use ForkLock.
// - `open`. Use `O_CLOEXEC` if available. Otherwise, may block,
// so live with the race.
// - `dup`. Use `F_DUPFD_CLOEXEC` or dup3 if available. Otherwise,
// does not block, so use ForkLock.
export let mutable fork_lock: sync_pkg::RWMutex

//go:linkname string_slice_ptr syscall.StringSlicePtr
// string_slice_ptr converts a slice of strings to a slice of pointers
// to NUL-terminated byte arrays. If any string contains a NUL byte
// this function panics instead of returning an error.
// Deprecated: Use `slice_ptr_from_strings` instead.
export function string_slice_ptr(ss: [string]) -> [&byte] {
    let mutable bb = ([&byte])::with_length(ss.length() + 1)
    {
        let mutable i = 0
        while i < ss.length() {
            bb[i] = string_byte_ptr(ss[i])
            i += 1
        }
    }
    bb[ss.length()] = nil
    return bb
}

//go:linkname slice_ptr_from_strings syscall.SlicePtrFromStrings
// slice_ptr_from_strings converts a slice of strings to a slice of
// pointers to NUL-terminated byte arrays. If any string contains
// a NUL byte, it returns (nil, `EINVAL`).
export function slice_ptr_from_strings(ss: [string]) -> ([&byte], Error) {
    let mutable n = 0
    for s in ss {
        if bytealg::index_byte_string(s, 0) != -1 {
            return (nil, EINVAL)
        }
        n += s.length() + 1
    }
    let mutable bb = ([&byte])::with_length(ss.length() + 1)
    let mutable b = ([byte])::with_length(n)
    n = 0
    for (i, s) in ss {
        bb[i] = &b[n]
        b[n..].copy_from(s)
        n += s.length() + 1
    }
    return (bb, nil)
}

//go:linkname close_on_exec syscall.CloseOnExec
export function close_on_exec(fd: integer) {
    fcntl(fd, F_SETFD, FD_CLOEXEC)
}

//go:linkname set_nonblock syscall.SetNonblock
export function set_nonblock(fd: integer, nonblocking: boolean) -> Error {
    let mutable err: Error = nil
    let mutable flag: integer = 0
    (flag, err) = fcntl(fd, F_GETFL, 0)
    if err != nil {
        return err
    }
    if (flag & O_NONBLOCK != 0) == nonblocking {
        return nil
    }
    if nonblocking {
        flag |= O_NONBLOCK
    } else {
        flag &= ~O_NONBLOCK
    }
    (_, err) = fcntl(fd, F_SETFL, flag)
    return err
}

// Credential holds user and group identities to be assumed
// by a child process started by `start_process`.
export struct Credential {
    export uid: uint32,
    export gid: uint32,
    export groups: [uint32],
    export no_set_groups: boolean,
}

// ProcAttr holds attributes that will be applied to a new process started
// by `start_process`.
export struct ProcAttr {
    export dir: string,
    export env: [string],
    export files: [uintptr],
    export sys: &SysProcAttr,
}

//go:linkname zero_proc_attr syscall.zeroProcAttr
let mutable zero_proc_attr: ProcAttr

//go:linkname zero_sys_proc_attr syscall.zeroSysProcAttr
let mutable zero_sys_proc_attr: SysProcAttr

//go:linkname fork_exec_inner syscall.forkExec
function fork_exec_inner(argv0: string, argv: [string], mutable attr: &ProcAttr) -> (integer, Error) {
    let mutable pid: integer = 0
    let mutable err: Error = nil
    let p: [integer; 2] = ([integer; 2])::zero()
    let mutable n: integer = 0
    let mutable err1: Errno = 0
    let mutable wstatus: WaitStatus = 0
    if attr == nil {
        attr = &zero_proc_attr
    }
    let mutable sys = attr.sys
    if sys == nil {
        sys = &zero_sys_proc_attr
    }
    let mutable argv0p: &byte = nil
    (argv0p, err) = byte_ptr_from_string(argv0)
    if err != nil {
        return (0, err)
    }
    let mutable argvp: [&byte] = nil
    (argvp, err) = slice_ptr_from_strings(argv)
    if err != nil {
        return (0, err)
    }
    let mutable envvp: [&byte] = nil
    (envvp, err) = slice_ptr_from_strings(attr.env)
    if err != nil {
        return (0, err)
    }
    if (runtime::GOOS == "freebsd" or runtime::GOOS == "dragonfly") and argv.length() > 0 and argv[0].length() > argv0.length() {
        argvp[0] = argv0p
    }
    let mutable chroot: &byte = nil
    if sys.chroot != "" {
        (chroot, err) = byte_ptr_from_string(sys.chroot)
        if err != nil {
            return (0, err)
        }
    }
    let mutable dir: &byte = nil
    if attr.dir != "" {
        (dir, err) = byte_ptr_from_string(attr.dir)
        if err != nil {
            return (0, err)
        }
    }
    if sys.setctty and sys.foreground {
        return (0, errorspkg::new("both Setctty and Foreground set in SysProcAttr"))
    }
    if sys.setctty and sys.ctty >= attr.files.length() {
        return (0, errorspkg::new("Setctty set but Ctty not valid in child"))
    }
    acquire_fork_lock()
    {
        err = fork_exec_pipe(p[..])
        if err != nil {
            release_fork_lock()
            return (0, err)
        }
    }
    (pid, err1) = fork_and_exec_in_child(argv0p, argvp, envvp, chroot, dir, attr, sys, p[1])
    if err1 != 0 {
        close(p[0])
        close(p[1])
        release_fork_lock()
        return (0, err1 as Errno)
    }
    release_fork_lock()
    close(p[1])
    loop {
        (n, err) = readlen(p[0], (&err1) as unsafe::Pointer as &byte, unsafe::sizeof(err1) as integer)
        if err != EINTR {
            break
        }
    }
    close(p[0])
    if err != nil or n != 0 {
        if n == unsafe::sizeof(err1) as integer {
            err = err1 as Errno
        }
        if err == nil {
            err = EPIPE
        }
        let (_, mutable err1) = wait4(pid, &wstatus, 0, nil)
        while err1 == EINTR {
            (_, err1) = wait4(pid, &wstatus, 0, nil)
        }
        fork_and_exec_failure_cleanup(attr, sys)
        return (0, err)
    }
    return (pid, nil)
}

//go:linkname fork_exec syscall.ForkExec
// Combination of fork and exec, careful to be thread safe.
export function fork_exec(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, Error) {
    return fork_exec_inner(argv0, argv, attr)
}

//go:linkname start_process syscall.StartProcess
// start_process wraps `fork_exec` for package os.
export function start_process(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, uintptr, Error) {
    let mutable pid: integer = 0
    let mutable err: Error = nil
    (pid, err) = fork_exec_inner(argv0, argv, attr)
    return (pid, 0, err)
}

//go:linkname runtime_before_exec syscall.runtime_BeforeExec
// Implemented in runtime package.
extern function runtime_before_exec()

//go:linkname runtime_after_exec syscall.runtime_AfterExec
extern function runtime_after_exec()

//go:linkname execve_libc syscall.execveLibc
// execve_libc is non-nil on OS using libc syscall, set to execve in exec_libc.go; this
// avoids a build dependency for other platforms.
let mutable execve_libc: (&byte, &&byte, &&byte) -> Error

//go:linkname exec syscall.Exec
// exec invokes the execve(2) system call.
export function exec(argv0: string, argv: [string], envv: [string]) -> Error {
    let mutable err: Error = nil
    let mutable argv0p: &byte = nil
    (argv0p, err) = byte_ptr_from_string(argv0)
    if err != nil {
        return err
    }
    let mutable argvp: [&byte] = nil
    (argvp, err) = slice_ptr_from_strings(argv)
    if err != nil {
        return err
    }
    let mutable envvp: [&byte] = nil
    (envvp, err) = slice_ptr_from_strings(envv)
    if err != nil {
        return err
    }
    runtime_before_exec()
    let rlim = orig_rlimit_nofile.load()
    if rlim != nil {
        setrlimit(RLIMIT_NOFILE, rlim)
    }
    let mutable err1: Error = nil
    when runtime::GOOS is {
        "aix" | "darwin" | "illumos" | "ios" | "openbsd" | "solaris" => {
            err1 = execve_libc(argv0p, &argvp[0], &envvp[0])
        }
        _ => {
            (_, _, err1) = raw_syscall(SYS_EXECVE, argv0p as unsafe::Pointer as uintptr, (&argvp[0]) as unsafe::Pointer as uintptr, (&envvp[0]) as unsafe::Pointer as uintptr)
        }
    }
    runtime_after_exec()
    return err1
}
