// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fork, exec, wait, etc.

// Translated from go1.27.5 src/syscall/exec_plan9.go
module syscall

import internal.strconv
import runtime
import sync
import unsafe

//go:linkname fork_lock syscall.ForkLock
// fork_lock is not used on plan9.
export let mutable fork_lock: sync::RWMutex

// gstringb reads a non-empty string from b, prefixed with a 16-bit length in little-endian order.
// It returns the string as a byte slice, or nil if b is too short to contain the length or
// the full string.
//go:nosplit
function gstringb(mutable b: [byte]) -> [byte] {
    if b.length() < 2 {
        return nil
    }
    let mutable n: uint16 = 0
    (n, b) = gbit16(b)
    if n as integer > b.length() {
        return nil
    }
    return b[..<n]
}

// Offset of the name field in a 9P directory entry - see UnmarshalDir() in dir_plan9.go
const NAME_OFFSET = 39

// gdirname returns the first filename from a buffer of directory entries,
// and a slice containing the remaining directory entries.
// If the buffer doesn't start with a valid directory entry, the returned name is nil.
//go:nosplit
function gdirname(mutable buf: [byte]) -> ([byte], [byte]) {
    let mutable name: [byte] = nil
    let mutable rest: [byte] = nil
    if buf.length() < 2 {
        return (name, rest)
    }
    let mutable size: uint16 = 0
    (size, buf) = gbit16(buf)
    if size < STATFIXLEN or size as integer > buf.length() {
        return (name, rest)
    }
    name = gstringb(buf[NAME_OFFSET..<size])
    rest = buf[size..]
    return (name, rest)
}

//go:linkname string_slice_ptr syscall.StringSlicePtr
// string_slice_ptr converts a slice of strings to a slice of pointers
// to NUL-terminated byte arrays. If any string contains a NUL byte
// this function panics instead of returning an error.
// Deprecated: Use SlicePtrFromStrings instead.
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
// a NUL byte, it returns (nil, `einval`).
export function slice_ptr_from_strings(ss: [string]) -> ([&byte], Error) {
    let mutable err: Error = nil
    let mutable bb = ([&byte])::with_length(ss.length() + 1)
    {
        let mutable i = 0
        while i < ss.length() {
            (bb[i], err) = byte_ptr_from_string(ss[i])
            if err != nil {
                return (nil, err)
            }
            i += 1
        }
    }
    bb[ss.length()] = nil
    return (bb, nil)
}

// readdirnames returns the names of files inside the directory represented by dirfd.
function readdirnames(dirfd: integer) -> ([string], Error) {
    let mutable names: [string] = nil
    let err: Error = nil
    names = ([string])::with_capacity(100)
    let buf: [byte; STATMAX] = ([byte; 65535])::zero()
    loop {
        let (n, e) = read(dirfd, buf[..])
        if e != nil {
            return (nil, e)
        }
        if n == 0 {
            break
        }
        {
            let mutable b = buf[..<n]
            while b.length() > 0 {
                let mutable s: [byte] = nil
                (s, b) = gdirname(b)
                if s == nil {
                    return (nil, err_bad_stat)
                }
                names = names.appending(s as string)
            }
        }
    }
    return (names, err)
}

// name of the directory containing names and control files for all open file descriptors
let mutable dupdev

//go:linkname fork_and_exec_in_child syscall.forkAndExecInChild
// fork_and_exec_in_child forks the process, calling dup onto 0..fd.length()
// and finally invoking exec(argv0, argvv, envv) in the child.
// If a dup or exec fails, it writes the error string to pipe.
// (The pipe write end is close-on-exec so if exec succeeds, it will be closed.)
// In the child, this function must not acquire any locks, because
// they might have been locked at the time of the fork. This means
// no rescheduling, no malloc calls, and no new stack segments.
// The calls to RawSyscall are okay because they are assembly
// functions that do not grow the stack.
//go:norace
function fork_and_exec_in_child(argv0: &byte, mutable argv: [&byte], envv: [EnvItem], dir: &byte, attr: &ProcAttr, mutable pipe: integer, rflag: integer) -> (integer, Error) {
    let mutable r1: uintptr = 0
    let mutable nextfd: integer = 0
    let mutable i: integer = 0
    let mutable clearenv: integer = 0
    let mutable envfd: integer = 0
    let mutable errbuf: [byte; ERRMAX] = ([byte; 128])::zero()
    let mutable statbuf: [byte; STATMAX] = ([byte; 65535])::zero()
    let mutable dupdevfd: integer = 0
    let mutable n: integer = 0
    let mutable b: [byte] = nil
    let mutable fd = ([integer])::with_length(attr.files.length())
    nextfd = attr.files.length()
    for (i, ufd) in attr.files {
        if nextfd < ufd as integer {
            nextfd = ufd as integer
        }
        fd[i] = ufd as integer
    }
    nextfd += 1
    if envv != nil {
        clearenv = RFCENVG
    }
    (r1, _, _) = raw_syscall(SYS_RFORK, (RFPROC | RFFDG | RFREND | clearenv | rflag) as uintptr, 0, 0)
    if r1 != 0 {
        if r1 as int32 == -1 {
            return (0, new_error(errstr()))
        }
        return (r1 as integer, nil)
    }
    (r1, _, _) = raw_syscall(SYS_OPEN, dupdev as unsafe::Pointer as uintptr, O_RDONLY as uintptr, 0)
    dupdevfd = r1 as integer
    if dupdevfd == -1 {
        jump 'childerror
    }
    label 'dirloop:
    loop {
        (r1, _, _) = raw_syscall6(SYS_PREAD, dupdevfd as uintptr, (&statbuf[0]) as unsafe::Pointer as uintptr, statbuf.length() as uintptr, ~(0 as uintptr), ~(0 as uintptr), 0)
        n = r1 as integer
        when n is {
            -1 => {
                jump 'childerror
            }
            0 => {
                break 'dirloop
            }
        }
        {
            b = statbuf[..<n]
            while b.length() > 0 {
                let mutable s: [byte] = nil
                (s, b) = gdirname(b)
                if s == nil {
                    errbuf[..].copy_from(err_bad_stat.error())
                    jump 'childerror1
                }
                if s[s.length() - 1] == 'l' {
                    continue
                }
                close_fd_except(atoi(s) as integer, pipe, dupdevfd, fd)
            }
        }
    }
    raw_syscall(SYS_CLOSE, dupdevfd as uintptr, 0, 0)
    if envv != nil {
        {
            i = 0
            while i < envv.length() {
                (r1, _, _) = raw_syscall(SYS_CREATE, envv[i].name as unsafe::Pointer as uintptr, O_WRONLY as uintptr, 0o666 as uintptr)
                if r1 as int32 == -1 {
                    jump 'childerror
                }
                envfd = r1 as integer
                (r1, _, _) = raw_syscall6(SYS_PWRITE, envfd as uintptr, envv[i].value as unsafe::Pointer as uintptr, envv[i].nvalue as uintptr, ~(0 as uintptr), ~(0 as uintptr), 0)
                if r1 as int32 == -1 or r1 as integer != envv[i].nvalue {
                    jump 'childerror
                }
                (r1, _, _) = raw_syscall(SYS_CLOSE, envfd as uintptr, 0, 0)
                if r1 as int32 == -1 {
                    jump 'childerror
                }
                i += 1
            }
        }
    }
    if dir != nil {
        (r1, _, _) = raw_syscall(SYS_CHDIR, dir as unsafe::Pointer as uintptr, 0, 0)
        if r1 as int32 == -1 {
            jump 'childerror
        }
    }
    if pipe < nextfd {
        (r1, _, _) = raw_syscall(SYS_DUP, pipe as uintptr, nextfd as uintptr, 0)
        if r1 as int32 == -1 {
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
                (r1, _, _) = raw_syscall(SYS_DUP, fd[i] as uintptr, nextfd as uintptr, 0)
                if r1 as int32 == -1 {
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
                i += 1
                continue
            }
            (r1, _, _) = raw_syscall(SYS_DUP, fd[i] as uintptr, i as uintptr, 0)
            if r1 as int32 == -1 {
                jump 'childerror
            }
            i += 1
        }
    }
    {
        i = 0
        while i < fd.length() {
            if fd[i] >= fd.length() {
                raw_syscall(SYS_CLOSE, fd[i] as uintptr, 0, 0)
            }
            i += 1
        }
    }
    (r1, _, _) = raw_syscall(SYS_EXEC, argv0 as unsafe::Pointer as uintptr, (&argv[0]) as unsafe::Pointer as uintptr, 0)
    label 'childerror:
    raw_syscall(SYS_ERRSTR, (&errbuf[0]) as unsafe::Pointer as uintptr, errbuf.length() as uintptr, 0)
    label 'childerror1:
    errbuf[errbuf.length() - 1] = 0
    i = 0
    while i < errbuf.length() and errbuf[i] != 0 {
        i += 1
    }
    raw_syscall6(SYS_PWRITE, pipe as uintptr, (&errbuf[0]) as unsafe::Pointer as uintptr, i as uintptr, ~(0 as uintptr), ~(0 as uintptr), 0)
    loop {
        raw_syscall(SYS_EXITS, 0, 0, 0)
    }
}

//go:linkname close_fd_except syscall.closeFdExcept
// close the numbered file descriptor, unless it is fd1, fd2, or a member of fds.
//go:nosplit
function close_fd_except(n: integer, fd1: integer, fd2: integer, fds: [integer]) {
    if n == fd1 or n == fd2 {
        return
    }
    for fd in fds {
        if n == fd {
            return
        }
    }
    raw_syscall(SYS_CLOSE, n as uintptr, 0, 0)
}

//go:linkname cexec_pipe syscall.cexecPipe
function cexec_pipe(mutable p: [integer]) -> Error {
    let mutable e = pipe(p)
    if e != nil {
        return e
    }
    let mutable fd: integer = 0
    (fd, e) = open("#d/" + strconv::itoa(p[1]), O_RDWR | O_CLOEXEC)
    if e != nil {
        close(p[0])
        close(p[1])
        return e
    }
    close(p[1])
    p[1] = fd
    return nil
}

struct EnvItem {
    name: &byte,
    value: &byte,
    nvalue: integer,
}

export struct ProcAttr {
    export dir: string,
    export env: [string],
    export files: [uintptr],
    export sys: &SysProcAttr,
}

export struct SysProcAttr {
    export rfork: integer,
}

//go:linkname zero_proc_attr syscall.zeroProcAttr
let mutable zero_proc_attr: ProcAttr

//go:linkname zero_sys_proc_attr syscall.zeroSysProcAttr
let mutable zero_sys_proc_attr: SysProcAttr

//go:linkname fork_exec_inner syscall.forkExec
function fork_exec_inner(argv0: string, argv: [string], mutable attr: &ProcAttr) -> (integer, Error) {
    let mutable pid: integer = 0
    let mutable err: Error = nil
    let mutable p: [integer; 2] = ([integer; 2])::zero()
    let mutable n: integer = 0
    let errbuf: [byte; ERRMAX] = ([byte; 128])::zero()
    let mutable wmsg = Waitmsg {}
    if attr == nil {
        attr = &zero_proc_attr
    }
    let mutable sys = attr.sys
    if sys == nil {
        sys = &zero_sys_proc_attr
    }
    p[0] = -1
    p[1] = -1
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
    let mutable dest_dir = attr.dir
    if dest_dir == "" {
        wdmu.lock()
        dest_dir = wd_str
        wdmu.unlock()
    }
    let mutable dir: &byte = nil
    if dest_dir != "" {
        (dir, err) = byte_ptr_from_string(dest_dir)
        if err != nil {
            return (0, err)
        }
    }
    let mutable envv_parsed: [EnvItem] = nil
    if attr.env != nil {
        envv_parsed = ([EnvItem])::with_capacity(attr.env.length())
        for v in attr.env {
            let mutable i = 0
            while i < v.length() and v[i] != '=' {
                i += 1
            }
            let (envname, err) = byte_ptr_from_string("/env/" + v[..<i])
            if err != nil {
                return (0, err)
            }
            let mutable envvalue = ([byte])::with_length(v.length() - i)
            envvalue.copy_from(v[i + 1..])
            envv_parsed = envv_parsed.appending(EnvItem { name: envname, value: &envvalue[0], nvalue: v.length() - i })
        }
    }
    let e = cexec_pipe(p[..])
    if e != nil {
        return (0, e)
    }
    (pid, err) = fork_and_exec_in_child(argv0p, argvp, envv_parsed, dir, attr, p[1], sys.rfork)
    if err != nil {
        if p[0] >= 0 {
            close(p[0])
            close(p[1])
        }
        return (0, err)
    }
    close(p[1])
    (n, err) = read(p[0], errbuf[..])
    close(p[0])
    if err != nil or n != 0 {
        if n > 0 {
            err = new_error(errbuf[..<n] as string)
        } else if err == nil {
            err = new_error("failed to read exec status")
        }
        while wmsg.pid != pid {
            await_val(&wmsg)
        }
        return (0, err)
    }
    return (pid, nil)
}

struct WaitErr {
    export waitmsg: Waitmsg,
    err: Error,
}

export function (self_recv: WaitErr).exit_status() -> integer {
    return self_recv.waitmsg.exit_status()
}

export function (self_recv: WaitErr).exited() -> boolean {
    return self_recv.waitmsg.exited()
}

export function (self_recv: WaitErr).signaled() -> boolean {
    return self_recv.waitmsg.signaled()
}

let mutable procs: struct { export mutex: sync::Mutex, waits: {integer: Channel<&WaitErr>} }

//go:linkname start_process_inner syscall.startProcess
// start_process_inner starts a new task, tied to the OS
// thread, which runs the process and subsequently waits
// for it to finish, communicating the process stats back
// to any tasks that may have been waiting on it.
// Such a dedicated task is needed because on
// Plan 9, only the parent thread can wait for a child,
// whereas tasks tend to jump OS threads (e.g.,
// between starting a process and running Wait(), the
// task may have been rescheduled).
function start_process_inner(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, Error) {
    struct ForkRet {
        pid: integer,
        err: Error,
    }
    let forkc = Channel<ForkRet>::new(1)
    concurrently { function() {
        runtime::lock_os_thread()
        let mutable ret = ForkRet {}
        (ret.pid, ret.err) = fork_exec_inner(argv0, argv, attr)
        if ret.err != nil or ret.pid == 0 {
            forkc.send(ret)
            return
        }
        let waitc = Channel<&WaitErr>::new(1)
        procs.mutex.lock()
        if procs.waits == nil {
            procs.waits = ({integer: Channel<&WaitErr>})::new()
        }
        procs.waits[ret.pid] = waitc
        procs.mutex.unlock()
        forkc.send(ret)
        let mutable w = WaitErr {}
        while w.err == nil and w.waitmsg.pid != ret.pid {
            w.err = await_val(&w.waitmsg)
        }
        waitc.send(&w)
        waitc.close()
    }() }
    let ret = forkc.receive()
    return (ret.pid, ret.err)
}

//go:linkname fork_exec syscall.ForkExec
// Combination of fork and exec, careful to be thread safe.
export function fork_exec(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, Error) {
    return start_process_inner(argv0, argv, attr)
}

//go:linkname start_process syscall.StartProcess
// start_process wraps `fork_exec` for package os.
export function start_process(argv0: string, argv: [string], attr: &ProcAttr) -> (integer, uintptr, Error) {
    let mutable pid: integer = 0
    let mutable err: Error = nil
    (pid, err) = start_process_inner(argv0, argv, attr)
    return (pid, 0, err)
}

//go:linkname exec syscall.Exec
// Ordinary exec.
export function exec(argv0: string, argv: [string], envv: [string]) -> Error {
    let mutable err: Error = nil
    if envv != nil {
        let (r1, _, _) = raw_syscall(SYS_RFORK, RFCENVG, 0, 0)
        if r1 as int32 == -1 {
            return new_error(errstr())
        }
        for v in envv {
            let mutable i = 0
            while i < v.length() and v[i] != '=' {
                i += 1
            }
            let (fd, mutable e) = create("/env/" + v[..<i], O_WRONLY, 0o666)
            if e != nil {
                return e
            }
            (_, e) = write(fd, v[i + 1..] as [byte])
            if e != nil {
                close(fd)
                return e
            }
            close(fd)
        }
    }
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
    let (_, _, e1) = syscall(SYS_EXEC, argv0p as unsafe::Pointer as uintptr, (&argvp[0]) as unsafe::Pointer as uintptr, 0)
    return e1
}

//go:linkname wait_process syscall.WaitProcess
// wait_process waits until the pid of a
// running process is found in the queue of
// wait messages. It is used in conjunction
// with `fork_exec`/`start_process` to wait for a
// running process to exit.
export function wait_process(pid: integer, mutable w: &Waitmsg) -> Error {
    procs.mutex.lock()
    let ch = procs.waits[pid]
    procs.mutex.unlock()
    let mutable wmsg: &WaitErr = nil
    if ch != nil {
        wmsg = ch.receive()
        procs.mutex.lock()
        if procs.waits[pid] == ch {
            procs.waits.remove(pid)
        }
        procs.mutex.unlock()
    }
    if wmsg == nil {
        return new_error("process not found")
    }
    if wmsg.err != nil {
        return wmsg.err
    }
    if w != nil {
        *w = wmsg.waitmsg
    }
    return nil
}
