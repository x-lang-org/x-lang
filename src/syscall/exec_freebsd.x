// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/exec_freebsd.go
module syscall

import runtime
import unsafe

export struct SysProcAttr {
    export chroot: string,
    export credential: &Credential,
    export ptrace: boolean,
    export setsid: boolean,
    export setpgid: boolean,
    export setctty: boolean,
    export noctty: boolean,
    export ctty: integer,
    export foreground: boolean,
    export pgid: integer,
    export pdeathsig: Signal,
    export jail: integer,
}

const P_PID = 0

const PROC_PDEATHSIG_CTL = 11

//go:linkname runtime_before_fork syscall.runtime_BeforeFork
// Implemented in runtime package.
extern function runtime_before_fork()

//go:linkname runtime_after_fork syscall.runtime_AfterFork
extern function runtime_after_fork()

//go:linkname runtime_after_fork_in_child syscall.runtime_AfterForkInChild
extern function runtime_after_fork_in_child()

//go:linkname fork_and_exec_in_child syscall.forkAndExecInChild
// Fork, dup fd onto 0..fd.length(), and exec(argv0, argvv, envv) in child.
// If a dup or exec fails, write the errno error to pipe.
// (Pipe is close-on-exec so if exec succeeds, it will be closed.)
// In the child, this function must not acquire any locks, because
// they might have been locked at the time of the fork. This means
// no rescheduling, no malloc calls, and no new stack segments.
// For the same reason compiler does not race instrument it.
// The calls to RawSyscall are okay because they are assembly
// functions that do not grow the stack.
//go:norace
function fork_and_exec_in_child(argv0: &byte, mutable argv: [&byte], mutable envv: [&byte], chroot: &byte, dir: &byte, attr: &ProcAttr, mutable sys: &SysProcAttr, mutable pipe: integer) -> (integer, Errno) {
    let mutable r1: uintptr = 0
    let mutable err1: Errno = 0
    let mutable nextfd: integer = 0
    let mutable i: integer = 0
    let mutable pgrp: C_int = 0
    let mutable cred: &Credential = nil
    let mutable ngroups: uintptr = 0
    let mutable groups: uintptr = 0
    let mutable upid: uintptr = 0
    let mutable ppid: uintptr = 0
    let rlim = orig_rlimit_nofile.load()
    if sys.pdeathsig != 0 {
        (ppid, _, _) = raw_syscall(SYS_GETPID, 0, 0, 0)
    }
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
    (r1, _, err1) = raw_syscall(SYS_FORK, 0, 0, 0)
    if err1 != 0 {
        runtime_after_fork()
        return (0, err1)
    }
    if r1 != 0 {
        runtime_after_fork()
        return (r1 as integer, 0)
    }
    if sys.jail > 0 {
        (_, _, err1) = raw_syscall(SYS_JAIL_ATTACH, sys.jail as uintptr, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.ptrace {
        (_, _, err1) = raw_syscall(SYS_PTRACE, PTRACE_TRACEME as uintptr, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.setsid {
        (_, _, err1) = raw_syscall(SYS_SETSID, 0, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.setpgid or sys.foreground {
        (_, _, err1) = raw_syscall(SYS_SETPGID, 0, sys.pgid as uintptr, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.foreground {
        pgrp = sys.pgid as C_int
        if pgrp == 0 {
            (r1, _, err1) = raw_syscall(SYS_GETPID, 0, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
            pgrp = r1 as C_int
        }
        (_, _, err1) = raw_syscall(SYS_IOCTL, sys.ctty as uintptr, TIOCSPGRP as uintptr, (&pgrp) as unsafe::Pointer as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    runtime_after_fork_in_child()
    if chroot != nil {
        (_, _, err1) = raw_syscall(SYS_CHROOT, chroot as unsafe::Pointer as uintptr, 0, 0)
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
                (_, _, err1) = raw_syscall(SYS_SETGROUPS, ngroups, groups, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            (_, _, err1) = raw_syscall(SYS_SETGID, cred.gid as uintptr, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
            (_, _, err1) = raw_syscall(SYS_SETUID, cred.uid as uintptr, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
    if dir != nil {
        (_, _, err1) = raw_syscall(SYS_CHDIR, dir as unsafe::Pointer as uintptr, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.pdeathsig != 0 {
        when runtime::GOARCH is {
            "386" | "arm" => {
                (_, _, err1) = raw_syscall6(SYS_PROCCTL, P_PID, 0, 0, PROC_PDEATHSIG_CTL, (&sys.pdeathsig) as unsafe::Pointer as uintptr, 0)
            }
            _ => {
                (_, _, err1) = raw_syscall6(SYS_PROCCTL, P_PID, 0, PROC_PDEATHSIG_CTL, (&sys.pdeathsig) as unsafe::Pointer as uintptr, 0, 0)
            }
        }
        if err1 != 0 {
            jump 'childerror
        }
        (r1, _, _) = raw_syscall(SYS_GETPPID, 0, 0, 0)
        if r1 != ppid {
            (upid, _, _) = raw_syscall(SYS_GETPID, 0, 0, 0)
            (_, _, err1) = raw_syscall(SYS_KILL, upid, sys.pdeathsig as uintptr, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
    if pipe < nextfd {
        (_, _, err1) = raw_syscall(SYS_FCNTL, pipe as uintptr, F_DUP2_FD_CLOEXEC, nextfd as uintptr)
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
                (_, _, err1) = raw_syscall(SYS_FCNTL, fd[i] as uintptr, F_DUP2_FD_CLOEXEC, nextfd as uintptr)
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
                raw_syscall(SYS_CLOSE, i as uintptr, 0, 0)
                i += 1
                continue
            }
            if fd[i] == i {
                (_, _, err1) = raw_syscall(SYS_FCNTL, fd[i] as uintptr, F_SETFD, 0)
                if err1 != 0 {
                    jump 'childerror
                }
                i += 1
                continue
            }
            (_, _, err1) = raw_syscall(SYS_DUP2, fd[i] as uintptr, i as uintptr, 0)
            if err1 != 0 {
                jump 'childerror
            }
            i += 1
        }
    }
    {
        i = fd.length()
        while i < 3 {
            raw_syscall(SYS_CLOSE, i as uintptr, 0, 0)
            i += 1
        }
    }
    if sys.noctty {
        (_, _, err1) = raw_syscall(SYS_IOCTL, 0, TIOCNOTTY as uintptr, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.setctty {
        (_, _, err1) = raw_syscall(SYS_IOCTL, sys.ctty as uintptr, TIOCSCTTY as uintptr, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if rlim != nil {
        raw_syscall(SYS_SETRLIMIT, RLIMIT_NOFILE as uintptr, rlim as unsafe::Pointer as uintptr, 0)
    }
    (_, _, err1) = raw_syscall(SYS_EXECVE, argv0 as unsafe::Pointer as uintptr, (&argv[0]) as unsafe::Pointer as uintptr, (&envv[0]) as unsafe::Pointer as uintptr)
    label 'childerror:
    raw_syscall(SYS_WRITE, pipe as uintptr, (&err1) as unsafe::Pointer as uintptr, unsafe::sizeof(err1))
    loop {
        raw_syscall(SYS_EXIT, 253, 0, 0)
    }
}

//go:linkname fork_and_exec_failure_cleanup syscall.forkAndExecFailureCleanup
// fork_and_exec_failure_cleanup cleans up after an exec failure.
function fork_and_exec_failure_cleanup(attr: &ProcAttr, sys: &SysProcAttr) {
}
