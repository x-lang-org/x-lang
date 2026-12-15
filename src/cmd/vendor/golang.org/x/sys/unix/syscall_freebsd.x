// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// FreeBSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/syscall_freebsd.x
module unix

import errors
import sync as sync_pkg
import unsafe

//x:linkname osreldate_once cmd/vendor/golang.org/x/sys/unix.osreldateOnce
let mutable osreldate_once: sync_pkg::Once

let mutable osreldate: uint32

//x:linkname supports_abi cmd/vendor/golang.org/x/sys/unix.supportsABI
function supports_abi(ver: uint32) -> boolean {
    osreldate_once.do(function() {
        (osreldate, _) = sysctl_uint32("kern.osreldate")
    })
    return osreldate >= ver
}

// SockaddrDatalink implements the Sockaddr interface for AF_LINK type sockets.
export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 46],
    raw: RawSockaddrDatalink,
}

//x:linkname any_to_sockaddr_goos cmd/vendor/golang.org/x/sys/unix.anyToSockaddrGOOS
function any_to_sockaddr_goos(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    return (nil, EAFNOSUPPORT)
}

// Translate "kern.hostname" to []_C_int{0,1,2,3}.
function nametomib(name: string) -> ([C_int], Error) {
    let mib: [C_int] = nil
    let mutable err: Error = nil
    const SIZ = unsafe::sizeof(mib[0])
    let mutable buf: [C_int; CTL_MAXNAME + 2] = ([C_int; 26])::zero()
    let mutable n = (CTL_MAXNAME as uintptr) * SIZ
    let p = (&buf[0]) as unsafe::Pointer as &byte
    let (mutable bytes, _re_0_1) = byte_slice_from_string(name)
    err = _re_0_1
    if err != nil {
        return (nil, err)
    }
    {
        err = sysctl_inner([0, 3], p, &n, &bytes[0], name.length() as uintptr)
        if err != nil {
            return (nil, err)
        }
    }
    return (buf[0..<n / SIZ], nil)
}

//x:linkname dirent_ino cmd/vendor/golang.org/x/sys/unix.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.fileno), unsafe::sizeof(Dirent {}.fileno))
}

//x:linkname dirent_reclen cmd/vendor/golang.org/x/sys/unix.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//x:linkname dirent_namlen cmd/vendor/golang.org/x/sys/unix.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//x:linkname pipe cmd/vendor/golang.org/x/sys/unix.Pipe
export function pipe(p: [integer]) -> Error {
    return pipe2(p, 0)
}

//x:linkname pipe2 cmd/vendor/golang.org/x/sys/unix.Pipe2
export function pipe2(mutable p: [integer], flags: integer) -> Error {
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    let err = pipe2_inner(&pp, flags)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

//x:linkname getsockopt_ip_mreqn cmd/vendor/golang.org/x/sys/unix.GetsockoptIPMreqn
export function getsockopt_ip_mreqn(fd: integer, level: integer, opt: integer) -> (&IPMreqn, Error) {
    let mutable value = IPMreqn {}
    let mutable vallen = SIZEOF_IP_MREQN as Socklen
    let errno = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, errno)
}

//x:linkname setsockopt_ip_mreqn cmd/vendor/golang.org/x/sys/unix.SetsockoptIPMreqn
export function setsockopt_ip_mreqn(fd: integer, level: integer, opt: integer, mreq: &IPMreqn) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, unsafe::sizeof(*mreq))
}

//x:linkname getsockopt_xucred cmd/vendor/golang.org/x/sys/unix.GetsockoptXucred
// getsockopt_xucred is a getsockopt wrapper that returns an Xucred struct.
// The usual level and opt are SOL_LOCAL and LOCAL_PEERCRED, respectively.
export function getsockopt_xucred(fd: integer, level: integer, opt: integer) -> (&Xucred, Error) {
    let x = &Xucred {}
    let mutable vallen = SIZEOF_XUCRED as Socklen
    let err = getsockopt(fd, level, opt, x as unsafe::Pointer, &vallen)
    return (x, err)
}

//x:linkname accept4 cmd/vendor/golang.org/x/sys/unix.Accept4
export function accept4(fd: integer, flags: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept4_inner(fd, &rsa, &len, flags)
    if err != nil {
        return (nfd, sa, err)
    }
    if len > SIZEOF_SOCKADDR_ANY {
        panic("RawSockaddrAny too small")
    }
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//x:linkname getfsstat cmd/vendor/golang.org/x/sys/unix.Getfsstat
export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p0: unsafe::Pointer = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        p0 = (&buf[0]) as unsafe::Pointer
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    let (r0, _, e1) = syscall(SYS_GETFSSTAT, p0 as uintptr, bufsize, flags as uintptr)
    n = r0 as integer
    if e1 != 0 {
        err = e1
    }
    return (n, err)
}

//x:linkname uname cmd/vendor/golang.org/x/sys/unix.Uname
export function uname(mutable uname: &Utsname) -> Error {
    let mutable mib: [C_int] = [CTL_KERN, KERN_OSTYPE]
    let mutable n = unsafe::sizeof(uname.sysname)
    {
        let err = sysctl_inner(mib, &uname.sysname[0], &n, nil, 0)
        if err != nil and not errors::is(err, ENOMEM) {
            return err
        }
    }
    mib = [CTL_KERN, KERN_HOSTNAME]
    n = unsafe::sizeof(uname.nodename)
    {
        let err = sysctl_inner(mib, &uname.nodename[0], &n, nil, 0)
        if err != nil and not errors::is(err, ENOMEM) {
            return err
        }
    }
    mib = [CTL_KERN, KERN_OSRELEASE]
    n = unsafe::sizeof(uname.release)
    {
        let err = sysctl_inner(mib, &uname.release[0], &n, nil, 0)
        if err != nil and not errors::is(err, ENOMEM) {
            return err
        }
    }
    mib = [CTL_KERN, KERN_VERSION]
    n = unsafe::sizeof(uname.version)
    {
        let err = sysctl_inner(mib, &uname.version[0], &n, nil, 0)
        if err != nil and not errors::is(err, ENOMEM) {
            return err
        }
    }
    for (i, b) in uname.version {
        if b == '\n' or b == '\t' {
            if i == uname.version.length() - 1 {
                uname.version[i] = 0
            } else {
                uname.version[i] = ' '
            }
        }
    }
    mib = [CTL_HW, HW_MACHINE]
    n = unsafe::sizeof(uname.machine)
    {
        let err = sysctl_inner(mib, &uname.machine[0], &n, nil, 0)
        if err != nil and not errors::is(err, ENOMEM) {
            return err
        }
    }
    return nil
}

//x:linkname stat cmd/vendor/golang.org/x/sys/unix.Stat
export function stat(path: string, st: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, st, 0)
}

//x:linkname lstat cmd/vendor/golang.org/x/sys/unix.Lstat
export function lstat(path: string, st: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, st, AT_SYMLINK_NOFOLLOW)
}

//x:linkname getdents cmd/vendor/golang.org/x/sys/unix.Getdents
export function getdents(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdirentries(fd, buf, nil)
}

//x:linkname getdirentries cmd/vendor/golang.org/x/sys/unix.Getdirentries
export function getdirentries(fd: integer, buf: [byte], mutable basep: &uintptr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if basep == nil or unsafe::sizeof(*basep) == 8 {
        return getdirentries_inner(fd, buf, basep as unsafe::Pointer as &uint64)
    }
    let mutable base: uint64 = (*basep) as uint64
    (n, err) = getdirentries_inner(fd, buf, &base)
    *basep = base as uintptr
    if base >> 32 != 0 {
        err = EIO
    }
    return (n, err)
}

//x:linkname mknod cmd/vendor/golang.org/x/sys/unix.Mknod
export function mknod(path: string, mode: uint32, dev: uint64) -> Error {
    return mknodat(AT_FDCWD, path, mode, dev)
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

//x:linkname ptrace_attach cmd/vendor/golang.org/x/sys/unix.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace(PT_ATTACH, pid, 0, 0)
}

//x:linkname ptrace_cont cmd/vendor/golang.org/x/sys/unix.PtraceCont
export function ptrace_cont(pid: integer, signal: integer) -> Error {
    return ptrace(PT_CONTINUE, pid, 1, signal)
}

//x:linkname ptrace_detach cmd/vendor/golang.org/x/sys/unix.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace(PT_DETACH, pid, 1, 0)
}

//x:linkname ptrace_get_fp_regs cmd/vendor/golang.org/x/sys/unix.PtraceGetFpRegs
export function ptrace_get_fp_regs(pid: integer, fpregsout: &FpReg) -> Error {
    return ptrace_ptr(PT_GETFPREGS, pid, fpregsout as unsafe::Pointer, 0)
}

//x:linkname ptrace_get_regs cmd/vendor/golang.org/x/sys/unix.PtraceGetRegs
export function ptrace_get_regs(pid: integer, regsout: &Reg) -> Error {
    return ptrace_ptr(PT_GETREGS, pid, regsout as unsafe::Pointer, 0)
}

//x:linkname ptrace_io cmd/vendor/golang.org/x/sys/unix.PtraceIO
export function ptrace_io(req: integer, pid: integer, offs: uintptr, mutable out: [byte], countin: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable io_desc = PtraceIoDesc { op: req as int32, offs: offs }
    if countin > 0 {
        _ = out[..<countin]
        io_desc.addr = &out[0]
    } else if out != nil {
        io_desc.addr = (&zero) as unsafe::Pointer as &byte
    }
    io_desc.set_len(countin)
    err = ptrace_ptr(PT_IO, pid, (&io_desc) as unsafe::Pointer, 0)
    return (io_desc.len as integer, err)
}

//x:linkname ptrace_lwp_events cmd/vendor/golang.org/x/sys/unix.PtraceLwpEvents
export function ptrace_lwp_events(pid: integer, enable: integer) -> Error {
    return ptrace(PT_LWP_EVENTS, pid, 0, enable)
}

//x:linkname ptrace_lwp_info cmd/vendor/golang.org/x/sys/unix.PtraceLwpInfo
export function ptrace_lwp_info(pid: integer, info: &PtraceLwpInfoStruct) -> Error {
    return ptrace_ptr(PT_LWPINFO, pid, info as unsafe::Pointer, unsafe::sizeof(*info) as integer)
}

//x:linkname ptrace_peek_data cmd/vendor/golang.org/x/sys/unix.PtracePeekData
export function ptrace_peek_data(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_io(PIOD_READ_D, pid, addr, out, SIZEOF_LONG)
}

//x:linkname ptrace_peek_text cmd/vendor/golang.org/x/sys/unix.PtracePeekText
export function ptrace_peek_text(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_io(PIOD_READ_I, pid, addr, out, SIZEOF_LONG)
}

//x:linkname ptrace_poke_data cmd/vendor/golang.org/x/sys/unix.PtracePokeData
export function ptrace_poke_data(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_io(PIOD_WRITE_D, pid, addr, data, SIZEOF_LONG)
}

//x:linkname ptrace_poke_text cmd/vendor/golang.org/x/sys/unix.PtracePokeText
export function ptrace_poke_text(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_io(PIOD_WRITE_I, pid, addr, data, SIZEOF_LONG)
}

//x:linkname ptrace_set_regs cmd/vendor/golang.org/x/sys/unix.PtraceSetRegs
export function ptrace_set_regs(pid: integer, regs: &Reg) -> Error {
    return ptrace_ptr(PT_SETREGS, pid, regs as unsafe::Pointer, 0)
}

//x:linkname ptrace_single_step cmd/vendor/golang.org/x/sys/unix.PtraceSingleStep
export function ptrace_single_step(pid: integer) -> Error {
    return ptrace(PT_STEP, pid, 1, 0)
}

//x:linkname dup3 cmd/vendor/golang.org/x/sys/unix.Dup3
export function dup3(oldfd: integer, newfd: integer, flags: integer) -> Error {
    if oldfd == newfd or flags & ~O_CLOEXEC != 0 {
        return EINVAL
    }
    let mutable how = F_DUP2_FD
    if flags & O_CLOEXEC != 0 {
        how = F_DUP2_FD_CLOEXEC
    }
    let (_, err) = fcntl(oldfd, how, newfd)
    return err
}
