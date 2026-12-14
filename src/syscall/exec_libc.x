// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || solaris
// This file handles forkAndExecInChild function for OS using libc syscall like AIX or Solaris.

// Translated from go1.27.5 src/syscall/exec_libc.go
module syscall

import runtime
import unsafe

export struct SysProcAttr {
    export chroot: string,
    export credential: &Credential,
    export setsid: boolean,
    export setpgid: boolean,
    export setctty: boolean,
    export noctty: boolean,
    export ctty: integer,
    export foreground: boolean,
    export pgid: integer,
}

//go:linkname runtime_before_fork syscall.runtime_BeforeFork
// Implemented in runtime package.
extern function runtime_before_fork()

//go:linkname runtime_after_fork syscall.runtime_AfterFork
extern function runtime_after_fork()

//go:linkname runtime_after_fork_in_child syscall.runtime_AfterForkInChild
extern function runtime_after_fork_in_child()

//go:linkname chdir_inner syscall.chdir
extern function chdir_inner(path: uintptr) -> Errno

extern function chroot1(path: uintptr) -> Errno

//go:linkname close_fd syscall.closeFD
extern function close_fd(fd: uintptr) -> Errno

extern function dup2child(old: uintptr, new: uintptr) -> (uintptr, Errno)

extern function execve(path: uintptr, argv: uintptr, envp: uintptr) -> Errno

//go:linkname exit_inner syscall.exit
extern function exit_inner(code: uintptr)

extern function fcntl1(fd: uintptr, cmd: uintptr, arg: uintptr) -> (uintptr, Errno)

extern function forkx(flags: uintptr) -> (uintptr, Errno)

//go:linkname getpid_inner syscall.getpid
extern function getpid_inner() -> (uintptr, Errno)

extern function ioctl(fd: uintptr, req: uintptr, arg: uintptr) -> Errno

//go:linkname setgid_inner syscall.setgid
extern function setgid_inner(gid: uintptr) -> Errno

extern function setgroups1(ngid: uintptr, gid: uintptr) -> Errno

extern function setrlimit1(which: uintptr, lim: unsafe::Pointer) -> Errno

extern function setsid() -> (uintptr, Errno)

//go:linkname setuid_inner syscall.setuid
extern function setuid_inner(uid: uintptr) -> Errno

//go:linkname setpgid_inner syscall.setpgid
extern function setpgid_inner(pid: uintptr, pgid: uintptr) -> Errno

extern function write1(fd: uintptr, buf: uintptr, nbyte: uintptr) -> (uintptr, Errno)

// syscall defines this global on our behalf to avoid a build dependency on other platforms
function init() {
    execve_libc = execve_libc_wrapper
}

//go:linkname execve_libc_wrapper syscall.execveLibcWrapper
function execve_libc_wrapper(path: &byte, argv: &&byte, envp: &&byte) -> Error {
    return execve(path as unsafe::Pointer as uintptr, argv as unsafe::Pointer as uintptr, envp as unsafe::Pointer as uintptr)
}

//go:linkname fork_and_exec_in_child syscall.forkAndExecInChild
// Fork, dup fd onto 0..fd.length(), and exec(argv0, argvv, envv) in child.
// If a dup or exec fails, write the errno error to pipe.
// (Pipe is close-on-exec so if exec succeeds, it will be closed.)
// In the child, this function must not acquire any locks, because
// they might have been locked at the time of the fork. This means
// no rescheduling, no malloc calls, and no new stack segments.
// We call hand-crafted syscalls, implemented in
// ../runtime/syscall_solaris.go, rather than generated libc wrappers
// because we need to avoid lazy-loading the functions (might malloc,
// split the stack, or acquire mutexes). We can't call RawSyscall
// because it's not safe even for BSD-subsystem calls.
//go:norace
function fork_and_exec_in_child(argv0: &byte, mutable argv: [&byte], mutable envv: [&byte], chroot: &byte, dir: &byte, attr: &ProcAttr, sys: &SysProcAttr, mutable pipe: integer) -> (integer, Errno) {
    let mutable r1: uintptr = 0
    let mutable err1: Errno = 0
    let mutable nextfd: integer = 0
    let mutable i: integer = 0
    let mutable pgrp: Pid_t = 0
    let mutable cred: &Credential = nil
    let mutable ngroups: uintptr = 0
    let mutable groups: uintptr = 0
    let rlim = orig_rlimit_nofile.load()
    let mutable fd = ([integer])::with_length(attr.files.length())
    nextfd = attr.files.length()
    for (i, ufd) in attr.files {
        if nextfd < ufd as integer {
            nextfd = ufd as integer
        }
        fd[i] = ufd as integer
    }
    nextfd += 1
    runtime_before_fork()
    (r1, err1) = forkx(0x1)
    if err1 != 0 {
        runtime_after_fork()
        return (0, err1)
    }
    if r1 != 0 {
        runtime_after_fork()
        return (r1 as integer, 0)
    }
    if sys.setsid {
        (_, err1) = setsid()
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.setpgid or sys.foreground {
        err1 = setpgid_inner(0, sys.pgid as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.foreground {
        pgrp = sys.pgid as Pid_t
        if pgrp == 0 {
            (r1, err1) = getpid_inner()
            if err1 != 0 {
                jump 'childerror
            }
            pgrp = r1 as Pid_t
        }
        err1 = ioctl(sys.ctty as uintptr, TIOCSPGRP as uintptr, (&pgrp) as unsafe::Pointer as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    runtime_after_fork_in_child()
    if chroot != nil {
        err1 = chroot1(chroot as unsafe::Pointer as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    {
        cred = sys.credential
        if cred != nil {
            ngroups = cred.groups.length() as uintptr
            groups = 0 as uintptr
            if ngroups > 0 {
                groups = (&cred.groups[0]) as unsafe::Pointer as uintptr
            }
            if not cred.no_set_groups {
                err1 = setgroups1(ngroups, groups)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            err1 = setgid_inner(cred.gid as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
            err1 = setuid_inner(cred.uid as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
    if dir != nil {
        err1 = chdir_inner(dir as unsafe::Pointer as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if pipe < nextfd {
        when runtime::GOOS is {
            "illumos" | "solaris" => {
                (_, err1) = fcntl1(pipe as uintptr, F_DUP2_FD_CLOEXEC, nextfd as uintptr)
            }
            _ => {
                (_, err1) = dup2child(pipe as uintptr, nextfd as uintptr)
                if err1 != 0 {
                    jump 'childerror
                }
                (_, err1) = fcntl1(nextfd as uintptr, F_SETFD, FD_CLOEXEC)
            }
        }
        if err1 != 0 {
            jump 'childerror
        }
        pipe = nextfd
        nextfd += 1
    }
    {
        i = 0
        while i < fd.length() {
            if fd[i] >= 0 and fd[i] < i {
                if nextfd == pipe {
                    nextfd += 1
                }
                when runtime::GOOS is {
                    "illumos" | "solaris" => {
                        (_, err1) = fcntl1(fd[i] as uintptr, F_DUP2_FD_CLOEXEC, nextfd as uintptr)
                    }
                    _ => {
                        (_, err1) = dup2child(fd[i] as uintptr, nextfd as uintptr)
                        if err1 != 0 {
                            jump 'childerror
                        }
                        (_, err1) = fcntl1(nextfd as uintptr, F_SETFD, FD_CLOEXEC)
                    }
                }
                if err1 != 0 {
                    jump 'childerror
                }
                fd[i] = nextfd
                nextfd += 1
            }
            i += 1
        }
    }
    {
        i = 0
        while i < fd.length() {
            if fd[i] == -1 {
                close_fd(i as uintptr)
                i += 1
                continue
            }
            if fd[i] == i {
                (_, err1) = fcntl1(fd[i] as uintptr, F_SETFD, 0)
                if err1 != 0 {
                    jump 'childerror
                }
                i += 1
                continue
            }
            (_, err1) = dup2child(fd[i] as uintptr, i as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
            i += 1
        }
    }
    {
        i = fd.length()
        while i < 3 {
            close_fd(i as uintptr)
            i += 1
        }
    }
    if sys.noctty {
        err1 = ioctl(0, TIOCNOTTY as uintptr, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.setctty {
        if TIOCSCTTY == 0 {
            err1 = ENOSYS
            jump 'childerror
        }
        err1 = ioctl(sys.ctty as uintptr, TIOCSCTTY as uintptr, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if rlim != nil {
        setrlimit1(RLIMIT_NOFILE, rlim as unsafe::Pointer)
    }
    err1 = execve(argv0 as unsafe::Pointer as uintptr, (&argv[0]) as unsafe::Pointer as uintptr, (&envv[0]) as unsafe::Pointer as uintptr)
    label 'childerror:
    write1(pipe as uintptr, (&err1) as unsafe::Pointer as uintptr, unsafe::sizeof(err1))
    loop {
        exit_inner(253)
    }
}

//go:linkname fork_and_exec_failure_cleanup syscall.forkAndExecFailureCleanup
// fork_and_exec_failure_cleanup cleans up after an exec failure.
function fork_and_exec_failure_cleanup(attr: &ProcAttr, sys: &SysProcAttr) {
}

//go:linkname ioctl_ptr syscall.ioctlPtr
function ioctl_ptr(fd: uintptr, req: uintptr, arg: unsafe::Pointer) -> Errno {
    return ioctl(fd, req, arg as uintptr)
}
