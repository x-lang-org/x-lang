// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Darwin system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_darwin.x
module unix

import fmt
import syscall as syscall_pkg
import unsafe

function fdopendir(fd: integer) -> (uintptr, Error) {
    let mutable dir: uintptr = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall_syscall_ptr(libc_fdopendir_trampoline_addr, fd as uintptr, 0, 0)
    dir = r0 as uintptr
    if e1 != 0 {
        err = errno_err(e1)
    }
    return (dir, err)
}

let mutable libc_fdopendir_trampoline_addr: uintptr

//x:linkname getdirentries cmd/vendor/golang.org/x/sys/unix.Getdirentries
export function getdirentries(fd: integer, mutable buf: [byte], basep: &uintptr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (mutable skip, _re_0_1) = seek(fd, 0, 1)
    err = _re_0_1
    if err != nil {
        return (0, err)
    }
    let (fd2, _re_1_1) = openat(fd, ".", O_RDONLY, 0)
    err = _re_1_1
    if err != nil {
        return (0, err)
    }
    let (d, _re_2_1) = fdopendir(fd2)
    err = _re_2_1
    if err != nil {
        close(fd2)
        return (0, err)
    }
    defer closedir(d)
    let mutable cnt: int64 = 0
    loop {
        let mutable entry = Dirent {}
        let mutable entryp: &Dirent = nil
        let e = readdir_r(d, &entry, &entryp)
        if e != 0 {
            return (n, errno_err(e))
        }
        if entryp == nil {
            break
        }
        if skip > 0 {
            skip -= 1
            cnt += 1
            continue
        }
        let reclen = entry.reclen as integer
        if reclen > buf.length() {
            break
        }
        let s = unsafe::slice((&entry) as unsafe::Pointer as &byte, reclen)
        buf.copy_from(s)
        buf = buf[reclen..]
        n += reclen
        cnt += 1
    }
    (_, err) = seek(fd, cnt, 0)
    if err != nil {
        return (n, err)
    }
    return (n, nil)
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
    export data: [int8; 12],
    raw: RawSockaddrDatalink,
}

// SockaddrCtl implements the Sockaddr interface for AF_SYSTEM type sockets.
export struct SockaddrCtl {
    export id: uint32,
    export unit: uint32,
    raw: RawSockaddrCtl,
}

function (mutable sa: &SockaddrCtl).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.sc_len = SIZEOF_SOCKADDR_CTL
    sa.raw.sc_family = AF_SYSTEM
    sa.raw.ss_sysaddr = AF_SYS_CONTROL
    sa.raw.sc_id = sa.id
    sa.raw.sc_unit = sa.unit
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_CTL, nil)
}

// SockaddrVM implements the Sockaddr interface for AF_VSOCK type sockets.
// SockaddrVM provides access to Darwin VM sockets: a mechanism that enables
// bidirectional communication between a hypervisor and its guest virtual
// machines.
export struct SockaddrVM {
    export cid: uint32,
    export port: uint32,
    raw: RawSockaddrVM,
}

function (mutable sa: &SockaddrVM).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.len = SIZEOF_SOCKADDR_VM
    sa.raw.family = AF_VSOCK
    sa.raw.port = sa.port
    sa.raw.cid = sa.cid
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_VM, nil)
}

//x:linkname any_to_sockaddr_goos cmd/vendor/golang.org/x/sys/unix.anyToSockaddrGOOS
function any_to_sockaddr_goos(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_SYSTEM => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrCtl
            if pp.ss_sysaddr == AF_SYS_CONTROL {
                let mutable sa = &SockaddrCtl {}
                sa.id = pp.sc_id
                sa.unit = pp.sc_unit
                return (sa, nil)
            }
        }
        AF_VSOCK => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrVM
            let sa = &SockaddrVM { cid: pp.cid, port: pp.port }
            return (sa, nil)
        }
    }
    return (nil, EAFNOSUPPORT)
}

// Some external packages rely on SYS___SYSCTL being defined to implement their
// own sysctl wrappers. Provide it here, even though direct syscalls are no
// longer supported on darwin.
export const SYS_SYSCTL_inner = SYS_SYSCTL

// Translate "kern.hostname" to []_C_int{0,1,2,3}.
function nametomib(name: string) -> ([C_int], Error) {
    let mib: [C_int] = nil
    let mutable err: Error = nil
    const SIZ = unsafe::sizeof(mib[0])
    let mutable buf: [C_int; CTL_MAXNAME + 2] = ([C_int; 14])::zero()
    let mutable n = (CTL_MAXNAME as uintptr) * SIZ
    let p = (&buf[0]) as unsafe::Pointer as &byte
    let (mutable bytes, _re_3_1) = byte_slice_from_string(name)
    err = _re_3_1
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
    return read_int(buf, unsafe::offsetof(Dirent {}.ino), unsafe::sizeof(Dirent {}.ino))
}

//x:linkname dirent_reclen cmd/vendor/golang.org/x/sys/unix.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//x:linkname dirent_namlen cmd/vendor/golang.org/x/sys/unix.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//x:linkname ptrace_attach cmd/vendor/golang.org/x/sys/unix.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace(PT_ATTACH, pid, 0, 0)
}

//x:linkname ptrace_detach cmd/vendor/golang.org/x/sys/unix.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace(PT_DETACH, pid, 0, 0)
}

//x:linkname ptrace_deny_attach cmd/vendor/golang.org/x/sys/unix.PtraceDenyAttach
export function ptrace_deny_attach() -> Error {
    return ptrace(PT_DENY_ATTACH, 0, 0, 0)
}

//x:linkname pipe cmd/vendor/golang.org/x/sys/unix.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let mutable x: [int32; 2] = ([int32; 2])::zero()
    err = pipe_inner(&x)
    if err == nil {
        p[0] = x[0] as integer
        p[1] = x[1] as integer
    }
    return err
}

//x:linkname getfsstat cmd/vendor/golang.org/x/sys/unix.Getfsstat
export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable p0: unsafe::Pointer = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        p0 = (&buf[0]) as unsafe::Pointer
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    return getfsstat_inner(p0, bufsize, flags)
}

//x:linkname xattr_pointer cmd/vendor/golang.org/x/sys/unix.xattrPointer
function xattr_pointer(mutable dest: [byte]) -> &byte {
    let mutable destp: &byte = nil
    if dest.length() > 0 {
        destp = &dest[0]
    }
    return destp
}

//x:linkname getxattr cmd/vendor/golang.org/x/sys/unix.Getxattr
export function getxattr(path: string, attr: string, dest: [byte]) -> (integer, Error) {
    return getxattr_inner(path, attr, xattr_pointer(dest), dest.length(), 0, 0)
}

//x:linkname lgetxattr cmd/vendor/golang.org/x/sys/unix.Lgetxattr
export function lgetxattr(link: string, attr: string, dest: [byte]) -> (integer, Error) {
    return getxattr_inner(link, attr, xattr_pointer(dest), dest.length(), 0, XATTR_NOFOLLOW)
}

//x:linkname fgetxattr cmd/vendor/golang.org/x/sys/unix.Fgetxattr
export function fgetxattr(fd: integer, attr: string, dest: [byte]) -> (integer, Error) {
    return fgetxattr_inner(fd, attr, xattr_pointer(dest), dest.length(), 0, 0)
}

//x:linkname setxattr cmd/vendor/golang.org/x/sys/unix.Setxattr
export function setxattr(path: string, attr: string, data: [byte], flags: integer) -> Error {
    return setxattr_inner(path, attr, xattr_pointer(data), data.length(), 0, flags)
}

//x:linkname lsetxattr cmd/vendor/golang.org/x/sys/unix.Lsetxattr
export function lsetxattr(link: string, attr: string, data: [byte], flags: integer) -> Error {
    return setxattr_inner(link, attr, xattr_pointer(data), data.length(), 0, flags | XATTR_NOFOLLOW)
}

//x:linkname fsetxattr cmd/vendor/golang.org/x/sys/unix.Fsetxattr
export function fsetxattr(fd: integer, attr: string, data: [byte], flags: integer) -> Error {
    return fsetxattr_inner(fd, attr, xattr_pointer(data), data.length(), 0, 0)
}

//x:linkname removexattr cmd/vendor/golang.org/x/sys/unix.Removexattr
export function removexattr(path: string, attr: string) -> Error {
    return removexattr_inner(path, attr, 0)
}

//x:linkname lremovexattr cmd/vendor/golang.org/x/sys/unix.Lremovexattr
export function lremovexattr(link: string, attr: string) -> Error {
    return removexattr_inner(link, attr, XATTR_NOFOLLOW)
}

//x:linkname fremovexattr cmd/vendor/golang.org/x/sys/unix.Fremovexattr
export function fremovexattr(fd: integer, attr: string) -> Error {
    return fremovexattr_inner(fd, attr, 0)
}

//x:linkname listxattr cmd/vendor/golang.org/x/sys/unix.Listxattr
export function listxattr(path: string, dest: [byte]) -> (integer, Error) {
    return listxattr_inner(path, xattr_pointer(dest), dest.length(), 0)
}

//x:linkname llistxattr cmd/vendor/golang.org/x/sys/unix.Llistxattr
export function llistxattr(link: string, dest: [byte]) -> (integer, Error) {
    return listxattr_inner(link, xattr_pointer(dest), dest.length(), XATTR_NOFOLLOW)
}

//x:linkname flistxattr cmd/vendor/golang.org/x/sys/unix.Flistxattr
export function flistxattr(fd: integer, dest: [byte]) -> (integer, Error) {
    return flistxattr_inner(fd, xattr_pointer(dest), dest.length(), 0)
}

//x:linkname kill cmd/vendor/golang.org/x/sys/unix.Kill
export function kill(pid: integer, signum: syscall_pkg::Signal) -> Error {
    return kill_inner(pid, signum as integer, 1)
}

//x:linkname ioctl_ctl_info cmd/vendor/golang.org/x/sys/unix.IoctlCtlInfo
export function ioctl_ctl_info(fd: integer, ctl_info: &CtlInfo) -> Error {
    return ioctl_ptr(fd, CTLIOCGINFO, ctl_info as unsafe::Pointer)
}

// IfreqMTU is struct ifreq used to get or set a network device's MTU.
export struct IfreqMTU {
    export name: [byte; IFNAMSIZ],
    export mtu: int32,
}

//x:linkname ioctl_get_ifreq_mtu cmd/vendor/golang.org/x/sys/unix.IoctlGetIfreqMTU
// ioctl_get_ifreq_mtu performs the SIOCGIFMTU ioctl operation on fd to get the MTU
// of the network device specified by ifname.
export function ioctl_get_ifreq_mtu(fd: integer, ifname: string) -> (&IfreqMTU, Error) {
    let mutable ifreq = IfreqMTU {}
    ifreq.name[..].copy_from(ifname)
    let err = ioctl_ptr(fd, SIOCGIFMTU, (&ifreq) as unsafe::Pointer)
    return (&ifreq, err)
}

//x:linkname ioctl_set_ifreq_mtu cmd/vendor/golang.org/x/sys/unix.IoctlSetIfreqMTU
// ioctl_set_ifreq_mtu performs the SIOCSIFMTU ioctl operation on fd to set the MTU
// of the network device specified by ifreq.Name.
export function ioctl_set_ifreq_mtu(fd: integer, ifreq: &IfreqMTU) -> Error {
    return ioctl_ptr(fd, SIOCSIFMTU, ifreq as unsafe::Pointer)
}

//x:linkname renamex_np cmd/vendor/golang.org/x/sys/unix.RenamexNp
export function renamex_np(from: string, to: string, flag: uint32) -> Error {
    return renamex_np_inner(from, to, flag)
}

//x:linkname renameatx_np cmd/vendor/golang.org/x/sys/unix.RenameatxNp
export function renameatx_np(fromfd: integer, from: string, tofd: integer, to: string, flag: uint32) -> Error {
    return renameatx_np_inner(fromfd, from, tofd, to, flag)
}

//x:linkname uname cmd/vendor/golang.org/x/sys/unix.Uname
export function uname(mutable uname: &Utsname) -> Error {
    let mutable mib: [C_int] = [CTL_KERN, KERN_OSTYPE]
    let mutable n = unsafe::sizeof(uname.sysname)
    {
        let err = sysctl_inner(mib, &uname.sysname[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_HOSTNAME]
    n = unsafe::sizeof(uname.nodename)
    {
        let err = sysctl_inner(mib, &uname.nodename[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_OSRELEASE]
    n = unsafe::sizeof(uname.release)
    {
        let err = sysctl_inner(mib, &uname.release[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_VERSION]
    n = unsafe::sizeof(uname.version)
    {
        let err = sysctl_inner(mib, &uname.version[0], &n, nil, 0)
        if err != nil {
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
        if err != nil {
            return err
        }
    }
    return nil
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    let mutable written: integer = 0
    let mutable err: Error = nil
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    let mutable length = count as int64
    err = sendfile_inner(infd, outfd, *offset, &length, nil, 0)
    written = length as integer
    return (written, err)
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

//x:linkname getsockopt_tcp_connection_info cmd/vendor/golang.org/x/sys/unix.GetsockoptTCPConnectionInfo
export function getsockopt_tcp_connection_info(fd: integer, level: integer, opt: integer) -> (&TCPConnectionInfo, Error) {
    let mutable value = TCPConnectionInfo {}
    let mutable vallen = SIZEOF_TCP_CONNECTION_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname sysctl_kinfo_proc cmd/vendor/golang.org/x/sys/unix.SysctlKinfoProc
export function sysctl_kinfo_proc(name: string, args: [integer]...) -> (&KinfoProc, Error) {
    let (mib, err) = sysctlmib(name, args...)
    if err != nil {
        return (nil, err)
    }
    let mutable kinfo = KinfoProc {}
    let mutable n = SIZEOF_KINFO_PROC as uintptr
    {
        let err = sysctl_inner(mib, (&kinfo) as unsafe::Pointer as &byte, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n != SIZEOF_KINFO_PROC {
        return (nil, EIO)
    }
    return (&kinfo, nil)
}

//x:linkname sysctl_kinfo_proc_slice cmd/vendor/golang.org/x/sys/unix.SysctlKinfoProcSlice
export function sysctl_kinfo_proc_slice(name: string, args: [integer]...) -> ([KinfoProc], Error) {
    let (mib, err) = sysctlmib(name, args...)
    if err != nil {
        return (nil, err)
    }
    loop {
        let mutable n = 0 as uintptr
        {
            let err = sysctl_inner(mib, nil, &n, nil, 0)
            if err != nil {
                return (nil, err)
            }
        }
        if n == 0 {
            return (nil, nil)
        }
        if n % SIZEOF_KINFO_PROC != 0 {
            return (nil, fmt::errorf("sysctl() returned a size of %d, which is not a multiple of %d", n, SIZEOF_KINFO_PROC))
        }
        let mutable buf = ([KinfoProc])::with_length(n / SIZEOF_KINFO_PROC)
        {
            let err = sysctl_inner(mib, (&buf[0]) as unsafe::Pointer as &byte, &n, nil, 0)
            if err != nil {
                if err == ENOMEM {
                    continue
                }
                return (nil, err)
            }
        }
        if n % SIZEOF_KINFO_PROC != 0 {
            return (nil, fmt::errorf("sysctl() returned a size of %d, which is not a multiple of %d", n, SIZEOF_KINFO_PROC))
        }
        return (buf[..<n / SIZEOF_KINFO_PROC], nil)
    }
}

//x:linkname pthread_chdir cmd/vendor/golang.org/x/sys/unix.PthreadChdir
export function pthread_chdir(path: string) -> Error {
    return pthread_chdir_np(path)
}

//x:linkname pthread_fchdir cmd/vendor/golang.org/x/sys/unix.PthreadFchdir
export function pthread_fchdir(fd: integer) -> Error {
    return pthread_fchdir_np(fd)
}

//x:linkname connectx cmd/vendor/golang.org/x/sys/unix.Connectx
// connectx calls connectx(2) to initiate a connection on a socket.
// srcIf, srcAddr, and dstAddr are filled into a `SaEndpoints` struct and passed as the endpoints argument.
// - srcIf is the optional source interface index. 0 means unspecified.
// - srcAddr is the optional source address. nil means unspecified.
// - dstAddr is the destination address.
// On success, Connectx returns the number of bytes enqueued for transmission.
export function connectx(fd: integer, src_if: uint32, src_addr: Sockaddr, dst_addr: Sockaddr, associd: SaeAssocID, flags: uint32, iov: [Iovec], connid: &SaeConnID) -> (uintptr, Error) {
    let mutable n: uintptr = 0
    let mutable err: Error = nil
    let mutable endpoints = SaEndpoints { srcif: src_if }
    if src_addr != nil {
        let (addrp, addrlen, err) = src_addr.sockaddr()
        if err != nil {
            return (0, err)
        }
        endpoints.srcaddr = addrp as &RawSockaddr
        endpoints.srcaddrlen = addrlen as uint32
    }
    if dst_addr != nil {
        let (addrp, addrlen, err) = dst_addr.sockaddr()
        if err != nil {
            return (0, err)
        }
        endpoints.dstaddr = addrp as &RawSockaddr
        endpoints.dstaddrlen = addrlen as uint32
    }
    err = connectx_inner(fd, &endpoints, associd, flags, iov, &n, connid)
    return (n, err)
}

//x:cgo_import_dynamic libc_fdopendir fdopendir "/usr/lib/libSystem.B.dylib"
