// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Support for pidfd was added during the course of a few Linux releases:
//  v5.1: pidfd_send_signal syscall;
//  v5.2: CLONE_PIDFD flag for clone syscall;
//  v5.3: pidfd_open syscall, clone3 syscall;
//  v5.4: P_PIDFD idtype support for waitid syscall;
//  v5.6: pidfd_getfd syscall.
//
// N.B. Alternative Linux implementations may not follow this ordering. e.g.,
// QEMU user mode 7.2 added pidfd_open, but CLONE_PIDFD was not added until
// 8.0.

// X 0.0.1 — src/os/pidfd_linux.x
module os

import internal.syscall.unix
import runtime
import sync
import syscall
import unsafe as _

//x:linkname ensure_pidfd os.ensurePidfd
// ensure_pidfd initializes the PidFD field in sysAttr if it is not already set.
// It returns the original or modified SysProcAttr struct and a flag indicating
// whether the PidFD should be duplicated before using.
function ensure_pidfd(sys_attr: &syscall::SysProcAttr) -> (&syscall::SysProcAttr, boolean) {
    if not pidfd_works() {
        return (sys_attr, false)
    }
    let mutable pidfd: integer = 0
    if sys_attr == nil {
        return (&syscall::SysProcAttr { pid_fd: &pidfd }, false)
    }
    if sys_attr.pid_fd == nil {
        let mutable new_sys = *sys_attr
        new_sys.pid_fd = &pidfd
        return (&new_sys, false)
    }
    return (sys_attr, true)
}

//x:linkname get_pidfd os.getPidfd
// get_pidfd returns the value of sysAttr.PidFD (or its duplicate if needDup is
// set) and a flag indicating whether the value can be used.
function get_pidfd(sys_attr: &syscall::SysProcAttr, need_dup: boolean) -> (uintptr, boolean) {
    if not pidfd_works() {
        return (0, false)
    }
    let mutable h = *sys_attr.pid_fd
    if need_dup {
        let (dup_h, e) = unix::fcntl(h, syscall::F_DUPFD_CLOEXEC, 0)
        if e != nil {
            return (0, false)
        }
        h = dup_h
    }
    return (h as uintptr, true)
}

//x:linkname pidfd_find os.pidfdFind
// pidfd_find returns the process handle for pid.
function pidfd_find(pid: integer) -> (uintptr, Error) {
    if not pidfd_works() {
        return (0, syscall::ENOSYS)
    }
    let (h, err) = unix::pid_fd_open(pid, 0)
    if err != nil {
        return (0, convert_esrch(err))
    }
    return (h, nil)
}

// Process.pidfd_wait waits for the process to complete,
// and updates the process status to done.
function (mutable p: &Process).pidfd_wait() -> (&ProcessState, Error) {
    let (handle, status) = p.handle_transient_acquire()
    when status is {
        STATUS_DONE_inner => {
            return (nil, new_syscall_error("wait", syscall::ECHILD))
        }
        STATUS_RELEASED => {
            return (nil, syscall::EINVAL)
        }
    }
    defer p.handle_transient_release()
    let mutable info = unix::SiginfoChild {}
    let mutable rusage = syscall::Rusage {}
    let err = ignoring_eintr(function() -> Error {
        return unix::waitid(unix::P_PIDFD, handle as integer, &info, syscall::WEXITED, &rusage)
    })
    if err != nil {
        return (nil, new_syscall_error("waitid", err))
    }
    p.do_release(STATUS_DONE_inner)
    return (&ProcessState { pid_field: info.pid as integer, status: info.wait_status(), rusage: &rusage }, nil)
}

// Process.pidfd_send_signal sends a signal to the process.
function (mutable p: &Process).pidfd_send_signal(s: syscall::Signal) -> Error {
    let (handle, status) = p.handle_transient_acquire()
    when status is {
        STATUS_DONE_inner => {
            return err_process_done
        }
        STATUS_RELEASED => {
            return err_process_released
        }
    }
    defer p.handle_transient_release()
    return convert_esrch(unix::pid_fd_send_signal(handle, s))
}

//x:linkname pidfd_works os.pidfdWorks
// pidfd_works returns whether we can use pidfd on this system.
function pidfd_works() -> boolean {
    return check_pidfd_once_inner() == nil
}

//x:linkname check_pidfd_once_inner os.checkPidfdOnce
// check_pidfd_once_inner is used to only check whether pidfd works once.
let check_pidfd_once_inner = sync::once_value(check_pidfd)

//x:linkname check_pidfd os.checkPidfd
// check_pidfd checks whether all required pidfd-related syscalls work. This
// consists of pidfd_open and pidfd_send_signal syscalls, waitid syscall with
// idtype of P_PIDFD, and clone(CLONE_PIDFD).
// Reasons for non-working pidfd syscalls include an older kernel and an
// execution environment in which the above system calls are restricted by
// seccomp or a similar technology.
function check_pidfd() -> Error {
    if runtime::GOOS == "android" {
        ignore_sigsys()
        defer restore_sigsys()
    }
    let (fd, mutable err) = unix::pid_fd_open(syscall::getpid(), 0)
    if err != nil {
        return new_syscall_error("pidfd_open", err)
    }
    defer syscall::close(fd as integer)
    err = ignoring_eintr(function() -> Error {
        let mutable info = unix::SiginfoChild {}
        return unix::waitid(unix::P_PIDFD, fd as integer, &info, syscall::WEXITED, nil)
    })
    if err != syscall::ECHILD {
        return new_syscall_error("pidfd_wait", err)
    }
    {
        let err = unix::pid_fd_send_signal(fd, 0)
        if err != nil {
            return new_syscall_error("pidfd_send_signal", err)
        }
    }
    {
        let err = check_clone_pidfd()
        if err != nil {
            return err
        }
    }
    return nil
}

// Provided by syscall.
//x:linkname check_clone_pidfd os.checkClonePidfd
extern function check_clone_pidfd() -> Error

// Provided by runtime.
//x:linkname ignore_sigsys os.ignoreSIGSYS
extern function ignore_sigsys()

//x:linkname restore_sigsys os.restoreSIGSYS
extern function restore_sigsys()
