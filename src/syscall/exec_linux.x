// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/syscall/exec_linux.go
module syscall

import errors as errpkg
import internal.strconv
import runtime
import unsafe

export const CLONE_VM = 0x00000100

export const CLONE_FS = 0x00000200

export const CLONE_FILES = 0x00000400

export const CLONE_SIGHAND = 0x00000800

export const CLONE_PIDFD = 0x00001000

export const CLONE_PTRACE = 0x00002000

export const CLONE_VFORK = 0x00004000

export const CLONE_PARENT = 0x00008000

export const CLONE_THREAD = 0x00010000

export const CLONE_NEWNS = 0x00020000

export const CLONE_SYSVSEM = 0x00040000

export const CLONE_SETTLS = 0x00080000

export const CLONE_PARENT_SETTID = 0x00100000

export const CLONE_CHILD_CLEARTID = 0x00200000

export const CLONE_DETACHED = 0x00400000

export const CLONE_UNTRACED = 0x00800000

export const CLONE_CHILD_SETTID = 0x01000000

export const CLONE_NEWCGROUP = 0x02000000

export const CLONE_NEWUTS = 0x04000000

export const CLONE_NEWIPC = 0x08000000

export const CLONE_NEWUSER = 0x10000000

export const CLONE_NEWPID = 0x20000000

export const CLONE_NEWNET = 0x40000000

export const CLONE_IO = 0x80000000

export const CLONE_CLEAR_SIGHAND = 0x100000000

export const CLONE_INTO_CGROUP = 0x200000000

export const CLONE_NEWTIME = 0x00000080

// SysProcIDMap holds Container ID to Host ID mappings used for User Namespaces in Linux.
// See user_namespaces(7).
// Note that User Namespaces are not available on a number of popular Linux
// versions (due to security issues), or are available but subject to AppArmor
// restrictions like in Ubuntu 24.04.
export struct SysProcIDMap {
    export container_id: integer,
    export host_id: integer,
    export size: integer,
}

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
    export cloneflags: uintptr,
    export unshareflags: uintptr,
    export uid_mappings: [SysProcIDMap],
    export gid_mappings: [SysProcIDMap],
    export gid_mappings_enable_setgroups: boolean,
    export ambient_caps: [uintptr],
    export use_cgroup_fd: boolean,
    export cgroup_fd: integer,
    export pid_fd: &integer,
}

let mutable none = ([byte; 5]) { 'n', 'o', 'n', 'e', 0 }

let mutable slash = ([byte; 2]) { '/', 0 }

//go:linkname force_clone3 syscall.forceClone3
let force_clone3 = false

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
function fork_and_exec_in_child(argv0: &byte, argv: [&byte], envv: [&byte], chroot: &byte, dir: &byte, attr: &ProcAttr, mutable sys: &SysProcAttr, pipe: integer) -> (integer, Errno) {
    let mutable pid: integer = 0
    let mutable err: Errno = 0
    let mutable upid: uintptr = 0
    let mutable pidfd: int32 = 0
    let mutable map_pipe: [integer; 2] = ([integer; 2])::zero()
    let mutable locked: boolean = false
    (upid, pidfd, err, map_pipe, locked) = fork_and_exec_in_child1(argv0, argv, envv, chroot, dir, attr, sys, pipe)
    if locked {
        runtime_after_fork()
    }
    if err != 0 {
        return (0, err)
    }
    pid = upid as integer
    if sys.pid_fd != nil {
        *sys.pid_fd = pidfd as integer
    }
    if sys.uid_mappings != nil or sys.gid_mappings != nil {
        close(map_pipe[0])
        let mutable err2: Errno = 0
        if sys.unshareflags & CLONE_NEWUSER == 0 {
            {
                let err = write_uid_gid_mappings(pid, sys)
                if err != nil {
                    err2 = assert_as<Errno>(err)
                }
            }
        }
        raw_syscall(SYS_WRITE, map_pipe[1] as uintptr, (&err2) as unsafe::Pointer as uintptr, unsafe::sizeof(err2))
        close(map_pipe[1])
    }
    return (pid, 0)
}

const LINUX_CAPABILITY_VERSION_3 = 0x20080522

struct CapHeader {
    version: uint32,
    pid: int32,
}

struct CapData {
    effective: uint32,
    permitted: uint32,
    inheritable: uint32,
}

struct Caps {
    hdr: CapHeader,
    data: [CapData; 2],
}

//go:linkname cap_to_index syscall.capToIndex
// See CAP_TO_INDEX in linux/capability.h:
function cap_to_index(cap: uintptr) -> uintptr {
    return cap >> 5
}

//go:linkname cap_to_mask syscall.capToMask
// See CAP_TO_MASK in linux/capability.h:
function cap_to_mask(cap: uintptr) -> uint32 {
    return 1 << ((cap & 31) as uint)
}

// CloneArgs holds arguments for clone3 Linux syscall.
struct CloneArgs {
    flags: uint64,
    pid_fd: uint64,
    child_tid: uint64,
    parent_tid: uint64,
    exit_signal: uint64,
    stack: uint64,
    stack_size: uint64,
    tls: uint64,
    set_tid: uint64,
    set_tid_size: uint64,
    cgroup: uint64,
}

//go:linkname fork_and_exec_in_child1 syscall.forkAndExecInChild1
// fork_and_exec_in_child1 implements the body of forkAndExecInChild up to
// the parent's post-fork path. This is a separate function so we can
// separate the child's and parent's stack frames if we're using
// vfork.
// This is go:noinline because the point is to keep the stack frames
// of this and forkAndExecInChild separate.
//go:noinline
//go:norace
//go:nocheckptr
function fork_and_exec_in_child1(argv0: &byte, mutable argv: [&byte], mutable envv: [&byte], chroot: &byte, dir: &byte, attr: &ProcAttr, sys: &SysProcAttr, mutable pipe: integer) -> (uintptr, int32, Errno, [integer; 2], boolean) {
    let mutable pid: uintptr = 0
    let mutable pidfd: int32 = 0
    let mutable err1: Errno = 0
    let map_pipe: [integer; 2] = ([integer; 2])::zero()
    let mutable locked: boolean = false
    const PR_CAP_AMBIENT = 0x2f
    const PR_CAP_AMBIENT_RAISE = 0x2
    let mutable err2: Errno = 0
    let mutable nextfd: integer = 0
    let mutable i: integer = 0
    let mutable caps = Caps {}
    let mutable fd1: uintptr = 0
    let mutable flags: uintptr = 0
    let mutable ppid: uintptr = 0
    let mutable puid: [byte] = nil
    let mutable psetgroups: [byte] = nil
    let mutable pgid: [byte] = nil
    let mutable uidmap: [byte] = nil
    let mutable setgroups: [byte] = nil
    let mutable gidmap: [byte] = nil
    let mutable clone3: &CloneArgs = nil
    let mutable pgrp: int32 = 0
    let mutable dirfd: integer = 0
    let mutable cred: &Credential = nil
    let mutable ngroups: uintptr = 0
    let mutable groups: uintptr = 0
    let mutable c: uintptr = 0
    let mutable rlim: &Rlimit = nil
    let mutable lim = Rlimit {}
    pidfd = -1
    rlim = orig_rlimit_nofile.load()
    if sys.uid_mappings != nil {
        puid = "/proc/self/uid_map\000" as [byte]
        uidmap = format_id_mappings(sys.uid_mappings)
    }
    if sys.gid_mappings != nil {
        psetgroups = "/proc/self/setgroups\000" as [byte]
        pgid = "/proc/self/gid_map\000" as [byte]
        if sys.gid_mappings_enable_setgroups {
            setgroups = "allow\000" as [byte]
        } else {
            setgroups = "deny\000" as [byte]
        }
        gidmap = format_id_mappings(sys.gid_mappings)
    }
    if sys.pdeathsig != 0 {
        (ppid, _) = raw_syscall_no_error(SYS_GETPID, 0, 0, 0)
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
    if sys.uid_mappings != nil or sys.gid_mappings != nil {
        {
            let err = fork_exec_pipe(map_pipe[..])
            if err != nil {
                err1 = assert_as<Errno>(err)
                return (pid, pidfd, err1, map_pipe, locked)
            }
        }
    }
    flags = sys.cloneflags
    if sys.cloneflags & CLONE_NEWUSER == 0 and sys.unshareflags & CLONE_NEWUSER == 0 {
        flags |= CLONE_VFORK | CLONE_VM
    }
    if sys.pid_fd != nil {
        flags |= CLONE_PIDFD
    }
    if sys.use_cgroup_fd or flags & CLONE_NEWTIME != 0 or force_clone3 {
        clone3 = &CloneArgs { flags: flags as uint64, exit_signal: SIGCHLD as uint64 }
        if sys.use_cgroup_fd {
            clone3.flags |= CLONE_INTO_CGROUP
            clone3.cgroup = sys.cgroup_fd as uint64
        }
        if sys.pid_fd != nil {
            clone3.pid_fd = (&pidfd) as unsafe::Pointer as uintptr as uint64
        }
    }
    runtime_before_fork()
    locked = true
    if clone3 != nil {
        (pid, err1) = raw_vfork_syscall(SYS_CLONE3, clone3 as unsafe::Pointer as uintptr, unsafe::sizeof(*clone3), 0)
    } else {
        flags |= SIGCHLD as uintptr
        if runtime::GOARCH == "s390x" {
            (pid, err1) = raw_vfork_syscall(SYS_CLONE, 0, flags, (&pidfd) as unsafe::Pointer as uintptr)
        } else {
            (pid, err1) = raw_vfork_syscall(SYS_CLONE, flags, 0, (&pidfd) as unsafe::Pointer as uintptr)
        }
    }
    if err1 != 0 or pid != 0 {
        return (pid, pidfd, err1, map_pipe, locked)
    }
    if sys.ambient_caps.length() > 0 {
        (_, _, err1) = raw_syscall6(SYS_PRCTL, PR_SET_KEEPCAPS, 1, 0, 0, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if sys.uid_mappings != nil or sys.gid_mappings != nil {
        {
            (_, _, err1) = raw_syscall(SYS_CLOSE, map_pipe[1] as uintptr, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
        (c, _, err1) = raw_syscall(SYS_READ, map_pipe[0] as uintptr, (&err2) as unsafe::Pointer as uintptr, unsafe::sizeof(err2))
        if err1 != 0 {
            jump 'childerror
        }
        if c != unsafe::sizeof(err2) {
            err1 = EINVAL
            jump 'childerror
        }
        if err2 != 0 {
            err1 = err2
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
        pgrp = sys.pgid as int32
        if pgrp == 0 {
            (pid, _) = raw_syscall_no_error(SYS_GETPID, 0, 0, 0)
            pgrp = pid as int32
        }
        (_, _, err1) = raw_syscall(SYS_IOCTL, sys.ctty as uintptr, TIOCSPGRP as uintptr, (&pgrp) as unsafe::Pointer as uintptr)
        if err1 != 0 {
            jump 'childerror
        }
    }
    runtime_after_fork_in_child()
    if sys.unshareflags != 0 {
        (_, _, err1) = raw_syscall(SYS_UNSHARE, sys.unshareflags, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
        if sys.unshareflags & CLONE_NEWUSER != 0 and sys.gid_mappings != nil {
            dirfd = AT_FDCWD as integer
            {
                (fd1, _, err1) = raw_syscall6(SYS_OPENAT, dirfd as uintptr, (&psetgroups[0]) as unsafe::Pointer as uintptr, O_WRONLY as uintptr, 0, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            (_, _, err1) = raw_syscall(SYS_WRITE, fd1, (&setgroups[0]) as unsafe::Pointer as uintptr, setgroups.length() as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
            {
                (_, _, err1) = raw_syscall(SYS_CLOSE, fd1, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            {
                (fd1, _, err1) = raw_syscall6(SYS_OPENAT, dirfd as uintptr, (&pgid[0]) as unsafe::Pointer as uintptr, O_WRONLY as uintptr, 0, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            (_, _, err1) = raw_syscall(SYS_WRITE, fd1, (&gidmap[0]) as unsafe::Pointer as uintptr, gidmap.length() as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
            {
                (_, _, err1) = raw_syscall(SYS_CLOSE, fd1, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
        }
        if sys.unshareflags & CLONE_NEWUSER != 0 and sys.uid_mappings != nil {
            dirfd = AT_FDCWD as integer
            {
                (fd1, _, err1) = raw_syscall6(SYS_OPENAT, dirfd as uintptr, (&puid[0]) as unsafe::Pointer as uintptr, O_WRONLY as uintptr, 0, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            (_, _, err1) = raw_syscall(SYS_WRITE, fd1, (&uidmap[0]) as unsafe::Pointer as uintptr, uidmap.length() as uintptr)
            if err1 != 0 {
                jump 'childerror
            }
            {
                (_, _, err1) = raw_syscall(SYS_CLOSE, fd1, 0, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
        }
        if sys.unshareflags & CLONE_NEWNS == CLONE_NEWNS {
            (_, _, err1) = raw_syscall6(SYS_MOUNT, (&none[0]) as unsafe::Pointer as uintptr, (&slash[0]) as unsafe::Pointer as uintptr, 0, MS_REC | MS_PRIVATE, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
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
            if not (sys.gid_mappings != nil and not sys.gid_mappings_enable_setgroups and ngroups == 0) and not cred.no_set_groups {
                (_, _, err1) = raw_syscall(SYS_SETGROUPS_inner, ngroups, groups, 0)
                if err1 != 0 {
                    jump 'childerror
                }
            }
            (_, _, err1) = raw_syscall(SYS_SETGID_inner, cred.gid as uintptr, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
            (_, _, err1) = raw_syscall(SYS_SETUID_inner, cred.uid as uintptr, 0, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
    if sys.ambient_caps.length() != 0 {
        caps.hdr.version = LINUX_CAPABILITY_VERSION_3
        {
            (_, _, err1) = raw_syscall(SYS_CAPGET, (&caps.hdr) as unsafe::Pointer as uintptr, (&caps.data[0]) as unsafe::Pointer as uintptr, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
        for _range_v in sys.ambient_caps {
            c = _range_v
            let idx = cap_to_index(c) as integer
            if idx >= caps.data.length() {
                err1 = EINVAL
                jump 'childerror
            }
            caps.data[idx].permitted |= cap_to_mask(c)
            caps.data[idx].inheritable |= cap_to_mask(c)
        }
        {
            (_, _, err1) = raw_syscall(SYS_CAPSET, (&caps.hdr) as unsafe::Pointer as uintptr, (&caps.data[0]) as unsafe::Pointer as uintptr, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
        for _range_v in sys.ambient_caps {
            c = _range_v
            (_, _, err1) = raw_syscall6(SYS_PRCTL, PR_CAP_AMBIENT, PR_CAP_AMBIENT_RAISE as uintptr, c, 0, 0, 0)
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
        (_, _, err1) = raw_syscall6(SYS_PRCTL, PR_SET_PDEATHSIG, sys.pdeathsig as uintptr, 0, 0, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
        (pid, _) = raw_syscall_no_error(SYS_GETPPID, 0, 0, 0)
        if pid != ppid {
            (pid, _) = raw_syscall_no_error(SYS_GETPID, 0, 0, 0)
            (_, _, err1) = raw_syscall(SYS_KILL, pid, sys.pdeathsig as uintptr, 0)
            if err1 != 0 {
                jump 'childerror
            }
        }
    }
    if pipe < nextfd {
        (_, _, err1) = raw_syscall(SYS_DUP3, pipe as uintptr, nextfd as uintptr, O_CLOEXEC)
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
                (_, _, err1) = raw_syscall(SYS_DUP3, fd[i] as uintptr, nextfd as uintptr, O_CLOEXEC)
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
                (_, _, err1) = raw_syscall(fcntl64_syscall, fd[i] as uintptr, F_SETFD, 0)
                if err1 != 0 {
                    jump 'childerror
                }
                i += 1
                continue
            }
            (_, _, err1) = raw_syscall(SYS_DUP3, fd[i] as uintptr, i as uintptr, 0)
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
        (_, _, err1) = raw_syscall(SYS_IOCTL, sys.ctty as uintptr, TIOCSCTTY as uintptr, 1)
        if err1 != 0 {
            jump 'childerror
        }
    }
    if rlim != nil {
        (_, _, err1) = raw_syscall6(SYS_PRLIMIT64, 0, RLIMIT_NOFILE, 0, (&lim) as unsafe::Pointer as uintptr, 0, 0)
        if err1 != 0 or (lim.cur == rlim.max - 1 and lim.max == rlim.max) {
            raw_syscall6(SYS_PRLIMIT64, 0, RLIMIT_NOFILE, rlim as unsafe::Pointer as uintptr, 0, 0, 0)
        }
    }
    if sys.ptrace {
        (_, _, err1) = raw_syscall(SYS_PTRACE, PTRACE_TRACEME as uintptr, 0, 0)
        if err1 != 0 {
            jump 'childerror
        }
    }
    (_, _, err1) = raw_syscall(SYS_EXECVE, argv0 as unsafe::Pointer as uintptr, (&argv[0]) as unsafe::Pointer as uintptr, (&envv[0]) as unsafe::Pointer as uintptr)
    label 'childerror:
    raw_syscall(SYS_WRITE, pipe as uintptr, (&err1) as unsafe::Pointer as uintptr, unsafe::sizeof(err1))
    loop {
        raw_syscall(SYS_EXIT, 253, 0, 0)
    }
}

//go:linkname format_id_mappings syscall.formatIDMappings
function format_id_mappings(id_map: [SysProcIDMap]) -> [byte] {
    let mutable data: [byte] = nil
    for im in id_map {
        data = data.extend(strconv::itoa(im.container_id) + " " + strconv::itoa(im.host_id) + " " + strconv::itoa(im.size) + "\n")
    }
    return data
}

//go:linkname write_id_mappings syscall.writeIDMappings
// write_id_mappings writes the user namespace User ID or Group ID mappings to the specified path.
function write_id_mappings(path: string, id_map: [SysProcIDMap]) -> Error {
    let (fd, err) = open(path, O_RDWR, 0)
    if err != nil {
        return err
    }
    {
        let (_, err) = write(fd, format_id_mappings(id_map))
        if err != nil {
            close(fd)
            return err
        }
    }
    {
        let err = close(fd)
        if err != nil {
            return err
        }
    }
    return nil
}

//go:linkname write_setgroups syscall.writeSetgroups
// write_setgroups writes to /proc/PID/setgroups "deny" if enable is false
// and "allow" if enable is true.
// This is needed since kernel 3.19, because you can't write gid_map without
// disabling setgroups() system call.
function write_setgroups(pid: integer, enable: boolean) -> Error {
    let sgf = "/proc/" + strconv::itoa(pid) + "/setgroups"
    let (fd, err) = open(sgf, O_RDWR, 0)
    if err != nil {
        return err
    }
    let mutable data: [byte] = nil
    if enable {
        data = "allow" as [byte]
    } else {
        data = "deny" as [byte]
    }
    {
        let (_, err) = write(fd, data)
        if err != nil {
            close(fd)
            return err
        }
    }
    return close(fd)
}

//go:linkname write_uid_gid_mappings syscall.writeUidGidMappings
// write_uid_gid_mappings writes User ID and Group ID mappings for user namespaces
// for a process and it is called from the parent process.
function write_uid_gid_mappings(pid: integer, sys: &SysProcAttr) -> Error {
    if sys.uid_mappings != nil {
        let uidf = "/proc/" + strconv::itoa(pid) + "/uid_map"
        {
            let err = write_id_mappings(uidf, sys.uid_mappings)
            if err != nil {
                return err
            }
        }
    }
    if sys.gid_mappings != nil {
        {
            let err = write_setgroups(pid, sys.gid_mappings_enable_setgroups)
            if err != nil and err != ENOENT {
                return err
            }
        }
        let gidf = "/proc/" + strconv::itoa(pid) + "/gid_map"
        {
            let err = write_id_mappings(gidf, sys.gid_mappings)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

//go:linkname fork_and_exec_failure_cleanup syscall.forkAndExecFailureCleanup
// fork_and_exec_failure_cleanup cleans up after an exec failure.
function fork_and_exec_failure_cleanup(attr: &ProcAttr, mutable sys: &SysProcAttr) {
    if sys.pid_fd != nil and *sys.pid_fd != -1 {
        close(*sys.pid_fd)
        *sys.pid_fd = -1
    }
}

// checkClonePidfd verifies that clone(CLONE_PIDFD) works by actually doing a
// clone.
//go:linkname os_check_clone_pidfd os.checkClonePidfd
function os_check_clone_pidfd() -> Error {
    let mutable pidfd = (-1) as int32
    let (pid, mutable errno) = do_check_clone_pidfd(&pidfd)
    if errno != 0 {
        return errno
    }
    if pidfd == -1 {
        let mutable err: Error = nil
        loop {
            let mutable status: WaitStatus = 0
            let flags = WCLONE as uint
            (_, err) = wait4(pid as integer, &status, flags as integer, nil)
            if err != EINTR {
                break
            }
        }
        if err != nil {
            return err
        }
        return errpkg::new("clone(CLONE_PIDFD) failed to return pidfd")
    }
    defer close(pidfd as integer)
    const IS64BIT = ~(0 as uint) >> 63
    struct SigInfo {
        export signo: int32,
        _pad0: struct { export errno: int32, export code: int32 },
        _pad1: [int32; IS64BIT],
        export pid: int32,
        export uid: uint32,
        export status: int32,
        _pad2: [byte; 128 - (6 + IS64BIT) * 4],
    }
    loop {
        const P_PIDFD = 3
        let mutable info = SigInfo {}
        (_, _, errno) = syscall6(SYS_WAITID, P_PIDFD, pidfd as uintptr, (&info) as unsafe::Pointer as uintptr, WEXITED | WCLONE, 0, 0)
        if errno != EINTR {
            break
        }
    }
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname do_check_clone_pidfd syscall.doCheckClonePidfd
// do_check_clone_pidfd implements the actual clone call of os_checkClonePidfd and
// child execution. This is a separate function so we can separate the child's
// and parent's stack frames if we're using vfork.
// This is go:noinline because the point is to keep the stack frames of this
// and os_checkClonePidfd separate.
//go:noinline
function do_check_clone_pidfd(pidfd: &int32) -> (uintptr, Errno) {
    let mutable pid: uintptr = 0
    let mutable errno: Errno = 0
    let flags = (CLONE_VFORK | CLONE_VM | CLONE_PIDFD) as uintptr
    if runtime::GOARCH == "s390x" {
        (pid, errno) = raw_vfork_syscall(SYS_CLONE, 0, flags, pidfd as unsafe::Pointer as uintptr)
    } else {
        (pid, errno) = raw_vfork_syscall(SYS_CLONE, flags, 0, pidfd as unsafe::Pointer as uintptr)
    }
    if errno != 0 or pid != 0 {
        return (pid, errno)
    }
    loop {
        raw_syscall(SYS_EXIT_GROUP, 0, 0, 0)
    }
}
