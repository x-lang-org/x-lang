// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linux system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux.x
module unix

import encoding.binary
import slices
import strconv
import syscall as syscall_pkg
import time as time_pkg
import unsafe

//x:linkname access cmd/vendor/golang.org/x/sys/unix.Access
export function access(path: string, mode: uint32) -> Error {
    return faccessat(AT_FDCWD, path, mode, 0)
}

//x:linkname chmod cmd/vendor/golang.org/x/sys/unix.Chmod
export function chmod(path: string, mode: uint32) -> Error {
    return fchmodat(AT_FDCWD, path, mode, 0)
}

//x:linkname chown cmd/vendor/golang.org/x/sys/unix.Chown
export function chown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, 0)
}

//x:linkname creat cmd/vendor/golang.org/x/sys/unix.Creat
export function creat(path: string, mode: uint32) -> (integer, Error) {
    return open(path, O_CREAT | O_WRONLY | O_TRUNC, mode)
}

//x:linkname epoll_create cmd/vendor/golang.org/x/sys/unix.EpollCreate
export function epoll_create(size: integer) -> (integer, Error) {
    if size <= 0 {
        return (-1, EINVAL)
    }
    return epoll_create1(0)
}

//x:linkname fanotify_mark cmd/vendor/golang.org/x/sys/unix.FanotifyMark
export function fanotify_mark(fd: integer, flags: uint, mask: uint64, dir_fd: integer, pathname: string) -> Error {
    let mutable err: Error = nil
    if pathname == "" {
        return fanotify_mark_inner(fd, flags, mask, dir_fd, nil)
    }
    let (p, _re_0_1) = byte_ptr_from_string(pathname)
    err = _re_0_1
    if err != nil {
        return err
    }
    return fanotify_mark_inner(fd, flags, mask, dir_fd, p)
}

//x:linkname fchmodat cmd/vendor/golang.org/x/sys/unix.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    if flags != 0 {
        let err = fchmodat2(dirfd, path, mode, flags)
        if err == ENOSYS {
            if flags & ~(AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH) != 0 {
                return EINVAL
            } else if flags & (AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH) != 0 {
                return EOPNOTSUPP
            }
        }
        return err
    }
    return fchmodat_inner(dirfd, path, mode)
}

//x:linkname inotify_init cmd/vendor/golang.org/x/sys/unix.InotifyInit
export function inotify_init() -> (integer, Error) {
    return inotify_init1(0)
}

//x:linkname link cmd/vendor/golang.org/x/sys/unix.Link
export function link(oldpath: string, newpath: string) -> Error {
    return linkat(AT_FDCWD, oldpath, AT_FDCWD, newpath, 0)
}

//x:linkname mkdir cmd/vendor/golang.org/x/sys/unix.Mkdir
export function mkdir(path: string, mode: uint32) -> Error {
    return mkdirat(AT_FDCWD, path, mode)
}

//x:linkname mknod cmd/vendor/golang.org/x/sys/unix.Mknod
export function mknod(path: string, mode: uint32, dev: integer) -> Error {
    return mknodat(AT_FDCWD, path, mode, dev)
}

//x:linkname open cmd/vendor/golang.org/x/sys/unix.Open
export function open(path: string, mode: integer, perm: uint32) -> (integer, Error) {
    return openat_inner(AT_FDCWD, path, mode | O_LARGEFILE, perm)
}

//x:linkname openat cmd/vendor/golang.org/x/sys/unix.Openat
export function openat(dirfd: integer, path: string, flags: integer, mode: uint32) -> (integer, Error) {
    return openat_inner(dirfd, path, flags | O_LARGEFILE, mode)
}

//x:linkname openat2 cmd/vendor/golang.org/x/sys/unix.Openat2
export function openat2(dirfd: integer, path: string, how: &OpenHow) -> (integer, Error) {
    return openat2_inner(dirfd, path, how, SIZEOF_OPEN_HOW)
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

//x:linkname ppoll cmd/vendor/golang.org/x/sys/unix.Ppoll
export function ppoll(mutable fds: [PollFd], timeout: &Timespec, sigmask: &Sigset_t) -> (integer, Error) {
    if fds.length() == 0 {
        return ppoll_inner(nil, 0, timeout, sigmask)
    }
    return ppoll_inner(&fds[0], fds.length(), timeout, sigmask)
}

//x:linkname poll cmd/vendor/golang.org/x/sys/unix.Poll
export function poll(fds: [PollFd], timeout: integer) -> (integer, Error) {
    let mutable ts: &Timespec = nil
    if timeout >= 0 {
        ts = &Timespec {}
        *ts = nsec_to_timespec((timeout as int64) * 1e6)
    }
    return ppoll(fds, ts, nil)
}

//x:linkname readlink cmd/vendor/golang.org/x/sys/unix.Readlink
export function readlink(path: string, buf: [byte]) -> (integer, Error) {
    return readlinkat(AT_FDCWD, path, buf)
}

//x:linkname rename cmd/vendor/golang.org/x/sys/unix.Rename
export function rename(oldpath: string, newpath: string) -> Error {
    return renameat(AT_FDCWD, oldpath, AT_FDCWD, newpath)
}

//x:linkname rmdir cmd/vendor/golang.org/x/sys/unix.Rmdir
export function rmdir(path: string) -> Error {
    return unlinkat(AT_FDCWD, path, AT_REMOVEDIR)
}

//x:linkname symlink cmd/vendor/golang.org/x/sys/unix.Symlink
export function symlink(oldpath: string, newpath: string) -> Error {
    return symlinkat(oldpath, AT_FDCWD, newpath)
}

//x:linkname unlink cmd/vendor/golang.org/x/sys/unix.Unlink
export function unlink(path: string) -> Error {
    return unlinkat(AT_FDCWD, path, 0)
}

//x:linkname utimes cmd/vendor/golang.org/x/sys/unix.Utimes
export function utimes(path: string, mutable tv: [Timeval]) -> Error {
    if tv == nil {
        let err = utimensat(AT_FDCWD, path, nil, 0)
        if err != ENOSYS {
            return err
        }
        return utimes_inner(path, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    let mutable ts: [Timespec; 2] = ([Timespec; 2])::zero()
    ts[0] = nsec_to_timespec(timeval_to_nsec(tv[0]))
    ts[1] = nsec_to_timespec(timeval_to_nsec(tv[1]))
    let err = utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
    if err != ENOSYS {
        return err
    }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname utimes_nano cmd/vendor/golang.org/x/sys/unix.UtimesNano
export function utimes_nano(path: string, ts: [Timespec]) -> Error {
    return utimes_nano_at(AT_FDCWD, path, ts, 0)
}

//x:linkname utimes_nano_at cmd/vendor/golang.org/x/sys/unix.UtimesNanoAt
export function utimes_nano_at(dirfd: integer, path: string, mutable ts: [Timespec], flags: integer) -> Error {
    if ts == nil {
        return utimensat(dirfd, path, nil, flags)
    }
    if ts.length() != 2 {
        return EINVAL
    }
    return utimensat(dirfd, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], flags)
}

//x:linkname futimesat cmd/vendor/golang.org/x/sys/unix.Futimesat
export function futimesat(dirfd: integer, path: string, mutable tv: [Timeval]) -> Error {
    if tv == nil {
        return futimesat_inner(dirfd, path, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    return futimesat_inner(dirfd, path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname futimes cmd/vendor/golang.org/x/sys/unix.Futimes
export function futimes(fd: integer, tv: [Timeval]) -> Error {
    return utimes("/proc/self/fd/" + strconv::itoa(fd), tv)
}

export const IMPLEMENTS_GETWD = true

//x:linkname getwd cmd/vendor/golang.org/x/sys/unix.Getwd
export function getwd() -> (string, Error) {
    let mutable err: Error = nil
    let buf: [byte; PATH_MAX] = ([byte; 4096])::zero()
    let (n, _re_1_1) = getcwd(buf[0..])
    err = _re_1_1
    if err != nil {
        return ("", err)
    }
    if n < 1 or n > buf.length() or buf[n - 1] != 0 {
        return ("", EINVAL)
    }
    if buf[0] != '/' {
        return ("", ENOENT)
    }
    return (buf[0..<n - 1] as string, nil)
}

//x:linkname getgroups cmd/vendor/golang.org/x/sys/unix.Getgroups
export function getgroups() -> ([integer], Error) {
    let mutable gids: [integer] = nil
    let mutable err: Error = nil
    let (mutable n, _re_2_1) = getgroups_inner(0, nil)
    err = _re_2_1
    if err != nil {
        return (nil, err)
    }
    if n == 0 {
        return (nil, nil)
    }
    if n < 0 or n > 1 << 20 {
        return (nil, EINVAL)
    }
    let mutable a = ([Gid_t])::with_length(n)
    (n, err) = getgroups_inner(n, &a[0])
    if err != nil {
        return (nil, err)
    }
    gids = ([integer])::with_length(n)
    for (i, v) in a[0..<n] {
        gids[i] = v as integer
    }
    return (gids, err)
}

//x:linkname setgroups cmd/vendor/golang.org/x/sys/unix.Setgroups
export function setgroups(gids: [integer]) -> Error {
    if gids.length() == 0 {
        return setgroups_inner(0, nil)
    }
    let mutable a = ([Gid_t])::with_length(gids.length())
    for (i, v) in gids {
        a[i] = v as Gid_t
    }
    return setgroups_inner(a.length(), &a[0])
}

export type WaitStatus = uint32

const MASK = 0x7F

const CORE = 0x80

const EXITED = 0x00

const STOPPED = 0x7F

const SHIFT = 8

export function (w: WaitStatus).exited() -> boolean {
    return w & MASK == EXITED
}

export function (w: WaitStatus).signaled() -> boolean {
    return w & MASK != STOPPED and w & MASK != EXITED
}

export function (w: WaitStatus).stopped() -> boolean {
    return w & 0xFF == STOPPED
}

export function (w: WaitStatus).continued() -> boolean {
    return w == 0xFFFF
}

export function (w: WaitStatus).core_dump() -> boolean {
    return w.signaled() and w & CORE != 0
}

export function (w: WaitStatus).exit_status() -> integer {
    if not w.exited() {
        return -1
    }
    return ((w >> SHIFT) as integer) & 0xFF
}

export function (w: WaitStatus).signal() -> syscall_pkg::Signal {
    if not w.signaled() {
        return -1
    }
    return (w & MASK) as syscall_pkg::Signal
}

export function (w: WaitStatus).stop_signal() -> syscall_pkg::Signal {
    if not w.stopped() {
        return -1
    }
    return ((w >> SHIFT) as syscall_pkg::Signal) & 0xFF
}

export function (w: WaitStatus).trap_cause() -> integer {
    if w.stop_signal() != SIGTRAP {
        return -1
    }
    return ((w >> SHIFT) as integer) >> 8
}

//x:linkname wait4 cmd/vendor/golang.org/x/sys/unix.Wait4
export function wait4(pid: integer, mutable wstatus: &WaitStatus, options: integer, rusage: &Rusage) -> (integer, Error) {
    let mutable wpid: integer = 0
    let mutable err: Error = nil
    let mutable status: C_int = 0
    (wpid, err) = wait4_inner(pid, &status, options, rusage)
    if wstatus != nil {
        *wstatus = status as WaitStatus
    }
    return (wpid, err)
}

//x:linkname mkfifo cmd/vendor/golang.org/x/sys/unix.Mkfifo
export function mkfifo(path: string, mode: uint32) -> Error {
    return mknod(path, mode | S_IFIFO, 0)
}

//x:linkname mkfifoat cmd/vendor/golang.org/x/sys/unix.Mkfifoat
export function mkfifoat(dirfd: integer, path: string, mode: uint32) -> Error {
    return mknodat(dirfd, path, mode | S_IFIFO, 0)
}

function (mutable sa: &SockaddrInet4).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_INET
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_INET4, nil)
}

function (mutable sa: &SockaddrInet6).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_INET6
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.scope_id = sa.zone_id
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_INET6, nil)
}

function (mutable sa: &SockaddrUnix).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    let name = sa.name
    let n = name.length()
    if n >= sa.raw.path.length() {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_UNIX
    for i in 0..<n {
        sa.raw.path[i] = name[i] as int8
    }
    let mutable sl = 2 as Socklen
    if n > 0 {
        sl += (n as Socklen) + 1
    }
    if sa.raw.path[0] == '@' or (sa.raw.path[0] == 0 and sl > 3) {
        sa.raw.path[0] = 0
        sl -= 1
    }
    return ((&sa.raw) as unsafe::Pointer, sl, nil)
}

// SockaddrLinklayer implements the Sockaddr interface for AF_PACKET type sockets.
export struct SockaddrLinklayer {
    export protocol: uint16,
    export ifindex: integer,
    export hatype: uint16,
    export pkttype: uint8,
    export halen: uint8,
    export addr: [byte; 8],
    raw: RawSockaddrLinklayer,
}

function (mutable sa: &SockaddrLinklayer).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.ifindex < 0 or sa.ifindex > 0x7fffffff {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_PACKET
    sa.raw.protocol = sa.protocol
    sa.raw.ifindex = sa.ifindex as int32
    sa.raw.hatype = sa.hatype
    sa.raw.pkttype = sa.pkttype
    sa.raw.halen = sa.halen
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_LINKLAYER, nil)
}

// SockaddrNetlink implements the Sockaddr interface for AF_NETLINK type sockets.
export struct SockaddrNetlink {
    export family: uint16,
    export pad: uint16,
    export pid: uint32,
    export groups: uint32,
    raw: RawSockaddrNetlink,
}

function (mutable sa: &SockaddrNetlink).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_NETLINK
    sa.raw.pad = sa.pad
    sa.raw.pid = sa.pid
    sa.raw.groups = sa.groups
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_NETLINK, nil)
}

// SockaddrHCI implements the Sockaddr interface for AF_BLUETOOTH type sockets
// using the HCI protocol.
export struct SockaddrHCI {
    export dev: uint16,
    export channel: uint16,
    raw: RawSockaddrHCI,
}

function (mutable sa: &SockaddrHCI).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_BLUETOOTH
    sa.raw.dev = sa.dev
    sa.raw.channel = sa.channel
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_HCI, nil)
}

// SockaddrL2 implements the Sockaddr interface for AF_BLUETOOTH type sockets
// using the L2CAP protocol.
export struct SockaddrL2 {
    export psm: uint16,
    export cid: uint16,
    export addr: [uint8; 6],
    export addr_type: uint8,
    raw: RawSockaddrL2,
}

function (mutable sa: &SockaddrL2).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_BLUETOOTH
    let mutable psm = (&sa.raw.psm) as unsafe::Pointer as &[byte; 2]
    psm[0] = sa.psm as byte
    psm[1] = (sa.psm >> 8) as byte
    for i in 0..<sa.addr.length() {
        sa.raw.bdaddr[i] = sa.addr[sa.addr.length() - 1 - i]
    }
    let mutable cid = (&sa.raw.cid) as unsafe::Pointer as &[byte; 2]
    cid[0] = sa.cid as byte
    cid[1] = (sa.cid >> 8) as byte
    sa.raw.bdaddr_type = sa.addr_type
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_L2, nil)
}

// SockaddrRFCOMM implements the Sockaddr interface for AF_BLUETOOTH type sockets
// using the RFCOMM protocol.
// Server example:
// fd, _ := Socket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM)
// _ = unix.Bind(fd, &unix.SockaddrRFCOMM{
// Channel: 1,
// Addr:    [6]uint8{0, 0, 0, 0, 0, 0}, // BDADDR_ANY or 00:00:00:00:00:00
// })
// _ = Listen(fd, 1)
// nfd, sa, _ := Accept(fd)
// fmt.Printf("conn addr=%v fd=%d", sa.(*unix.SockaddrRFCOMM).Addr, nfd)
// Read(nfd, buf)
// Client example:
// fd, _ := Socket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM)
// _ = Connect(fd, &SockaddrRFCOMM{
// Channel: 1,
// Addr:    [6]byte{0x11, 0x22, 0x33, 0xaa, 0xbb, 0xcc}, // CC:BB:AA:33:22:11
// })
// Write(fd, [byte](`hello`))
export struct SockaddrRFCOMM {
    export addr: [uint8; 6],
    export channel: uint8,
    raw: RawSockaddrRFCOMM,
}

function (mutable sa: &SockaddrRFCOMM).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_BLUETOOTH
    sa.raw.channel = sa.channel
    sa.raw.bdaddr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_RFCOMM, nil)
}

// SockaddrCAN implements the Sockaddr interface for AF_CAN type sockets.
// The RxID and TxID fields are used for transport protocol addressing in
// (CAN_TP16, CAN_TP20, CAN_MCNET, and CAN_ISOTP), they can be left with
// zero values for CAN_RAW and CAN_BCM sockets as they have no meaning.
// The SockaddrCAN struct must be bound to the socket file descriptor
// using Bind before the CAN socket can be used.
// // Read one raw CAN frame
// fd, _ := Socket(AF_CAN, SOCK_RAW, CAN_RAW)
// addr := &SockaddrCAN{Ifindex: index}
// Bind(fd, addr)
// frame := make([byte], 16)
// Read(fd, frame)
// The full SocketCAN documentation can be found in the linux kernel
// archives at: https://www.kernel.org/doc/Documentation/networking/can.txt
export struct SockaddrCAN {
    export ifindex: integer,
    export rx_id: uint32,
    export tx_id: uint32,
    raw: RawSockaddrCAN,
}

function (mutable sa: &SockaddrCAN).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.ifindex < 0 or sa.ifindex > 0x7fffffff {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_CAN
    sa.raw.ifindex = sa.ifindex as int32
    let rx = (&sa.rx_id) as unsafe::Pointer as &[byte; 4]
    for i in 0..<4 {
        sa.raw.addr[i] = rx[i]
    }
    let tx = (&sa.tx_id) as unsafe::Pointer as &[byte; 4]
    for i in 0..<4 {
        sa.raw.addr[i + 4] = tx[i]
    }
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_CAN, nil)
}

// SockaddrCANJ1939 implements the Sockaddr interface for AF_CAN using J1939
// protocol (https://en.wikipedia.org/wiki/SAE_J1939). For more information
// on the purposes of the fields, check the official linux kernel documentation
// available here: https://www.kernel.org/doc/Documentation/networking/j1939.rst
export struct SockaddrCANJ1939 {
    export ifindex: integer,
    export name: uint64,
    export pgn: uint32,
    export addr: uint8,
    raw: RawSockaddrCAN,
}

function (mutable sa: &SockaddrCANJ1939).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.ifindex < 0 or sa.ifindex > 0x7fffffff {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_CAN
    sa.raw.ifindex = sa.ifindex as int32
    let n = (&sa.name) as unsafe::Pointer as &[byte; 8]
    for i in 0..<8 {
        sa.raw.addr[i] = n[i]
    }
    let p = (&sa.pgn) as unsafe::Pointer as &[byte; 4]
    for i in 0..<4 {
        sa.raw.addr[i + 8] = p[i]
    }
    sa.raw.addr[12] = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_CAN, nil)
}

// SockaddrALG implements the Sockaddr interface for AF_ALG type sockets.
// SockaddrALG enables userspace access to the Linux kernel's cryptography
// subsystem. The Type and Name fields specify which type of hash or cipher
// should be used with a given socket.
// To create a file descriptor that provides access to a hash or cipher, both
// Bind and Accept must be used. Once the setup process is complete, input
// data can be written to the socket, processed by the kernel, and then read
// back as hash output or ciphertext.
// Here is an example of using an AF_ALG socket with SHA1 hashing.
// The initial socket setup process is as follows:
// // Open a socket to perform SHA1 hashing.
// fd, _ := unix.Socket(unix.AF_ALG, unix.SOCK_SEQPACKET, 0)
// addr := &unix.SockaddrALG{Type: "hash", Name: "sha1"}
// unix.Bind(fd, addr)
// // Note: unix.Accept does not work at this time; must invoke accept()
// // manually using unix.Syscall.
// hashfd, _, _ := unix.Syscall(unix.SYS_ACCEPT, uintptr(fd), 0, 0)
// Once a file descriptor has been returned from Accept, it may be used to
// perform SHA1 hashing. The descriptor is not safe for concurrent use, but
// may be re-used repeatedly with subsequent Write and Read operations.
// When hashing a small byte slice or string, a single Write and Read may
// be used:
// // Assume hashfd is already configured using the setup process.
// hash := os.NewFile(hashfd, "sha1")
// // Hash an input string and read the results. Each Write discards
// // previous hash state. Read always reads the current state.
// b := make([byte], 20)
// for i := 0; i < 2; i++ {
// io.WriteString(hash, "Hello, world.")
// hash.Read(b)
// fmt.Println(hex.EncodeToString(b))
// }
// // Output:
// // 2ae01472317d1935a84797ec1983ae243fc6aa28
// // 2ae01472317d1935a84797ec1983ae243fc6aa28
// For hashing larger byte slices, or byte streams such as those read from
// a file or socket, use Sendto with MSG_MORE to instruct the kernel to update
// the hash digest instead of creating a new one for a given chunk and finalizing it.
// // Assume hashfd and addr are already configured using the setup process.
// hash := os.NewFile(hashfd, "sha1")
// // Hash the contents of a file.
// f, _ := os.Open("/tmp/linux-4.10-rc7.tar.xz")
// b := make([byte], 4096)
// for {
// n, err := f.Read(b)
// if err == io.EOF {
// break
// }
// unix.Sendto(hashfd, b[:n], unix.MSG_MORE, addr)
// }
// hash.Read(b)
// fmt.Println(hex.EncodeToString(b))
// // Output: 85cdcad0c06eef66f805ecce353bec9accbeecc5
// For more information, see: http://www.chronox.de/crypto-API/crypto/userspace-if.html.
export struct SockaddrALG {
    export type: string,
    export name: string,
    export feature: uint32,
    export mask: uint32,
    raw: RawSockaddrALG,
}

function (mutable sa: &SockaddrALG).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.type.length() > sa.raw.type.length() - 1 {
        return (nil, 0, EINVAL)
    }
    if sa.name.length() > sa.raw.name.length() - 1 {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_ALG
    sa.raw.feat = sa.feature
    sa.raw.mask = sa.mask
    sa.raw.type[..].copy_from(sa.type)
    sa.raw.name[..].copy_from(sa.name)
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_ALG, nil)
}

// SockaddrVM implements the Sockaddr interface for AF_VSOCK type sockets.
// SockaddrVM provides access to Linux VM sockets: a mechanism that enables
// bidirectional communication between a hypervisor and its guest virtual
// machines.
export struct SockaddrVM {
    export cid: uint32,
    export port: uint32,
    export flags: uint8,
    raw: RawSockaddrVM,
}

function (mutable sa: &SockaddrVM).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_VSOCK
    sa.raw.port = sa.port
    sa.raw.cid = sa.cid
    sa.raw.flags = sa.flags
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_VM, nil)
}

export struct SockaddrXDP {
    export flags: uint16,
    export ifindex: uint32,
    export queue_id: uint32,
    export shared_umem_fd: uint32,
    raw: RawSockaddrXDP,
}

function (mutable sa: &SockaddrXDP).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_XDP
    sa.raw.flags = sa.flags
    sa.raw.ifindex = sa.ifindex
    sa.raw.queue_id = sa.queue_id
    sa.raw.shared_umem_fd = sa.shared_umem_fd
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_XDP, nil)
}

// This constant mirrors the #define of PX_PROTO_OE in
// linux/if_pppox.h. We're defining this by hand here instead of
// autogenerating through mkerrors.sh because including
// linux/if_pppox.h causes some declaration conflicts with other
// includes (linux/if_pppox.h includes linux/in.h, which conflicts
// with netinet/in.h). Given that we only need a single zero constant
// out of that file, it's cleaner to just define it by hand here.
const PX_PROTO_OE = 0

export struct SockaddrPPPoE {
    export sid: uint16,
    export remote: [byte],
    export dev: string,
    raw: RawSockaddrPPPoX,
}

function (mutable sa: &SockaddrPPPoE).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.remote.length() != 6 {
        return (nil, 0, EINVAL)
    }
    if sa.dev.length() > IFNAMSIZ - 1 {
        return (nil, 0, EINVAL)
    }
    *((&sa.raw[0]) as unsafe::Pointer as &uint16) = AF_PPPOX
    binary::big_endian.put_uint32(sa.raw[2..<6], PX_PROTO_OE)
    binary::big_endian.put_uint16(sa.raw[6..<8], sa.sid)
    sa.raw[8..<14].copy_from(sa.remote)
    sa.raw[14..<14 + IFNAMSIZ].clear()
    sa.raw[14..].copy_from(sa.dev)
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_PP_PO_X, nil)
}

// SockaddrTIPC implements the Sockaddr interface for AF_TIPC type sockets.
// For more information on TIPC, see: http://tipc.sourceforge.net/.
export struct SockaddrTIPC {
    export scope: integer,
    export addr: TIPCAddr,
    raw: RawSockaddrTIPC,
}

// TIPCAddr is implemented by types that can be used as an address for
// SockaddrTIPC. It is only implemented by *TIPCSocketAddr, *TIPCServiceRange,
// and *TIPCServiceName.
export interface TIPCAddr {
    private function tipc_addrtype() -> uint8
    private function tipc_addr() -> [byte; 12]
}

function (sa: &TIPCSocketAddr).tipc_addr() -> [byte; 12] {
    let out: [byte; 12] = ([byte; 12])::zero()
    out[..].copy_from((*(sa as unsafe::Pointer as &[byte; unsafe::sizeof(TIPCSocketAddr {})]))[..])
    return out
}

function (sa: &TIPCSocketAddr).tipc_addrtype() -> uint8 {
    return TIPC_SOCKET_ADDR
}

function (sa: &TIPCServiceRange).tipc_addr() -> [byte; 12] {
    let out: [byte; 12] = ([byte; 12])::zero()
    out[..].copy_from((*(sa as unsafe::Pointer as &[byte; unsafe::sizeof(TIPCServiceRange {})]))[..])
    return out
}

function (sa: &TIPCServiceRange).tipc_addrtype() -> uint8 {
    return TIPC_SERVICE_RANGE
}

function (sa: &TIPCServiceName).tipc_addr() -> [byte; 12] {
    let out: [byte; 12] = ([byte; 12])::zero()
    out[..].copy_from((*(sa as unsafe::Pointer as &[byte; unsafe::sizeof(TIPCServiceName {})]))[..])
    return out
}

function (sa: &TIPCServiceName).tipc_addrtype() -> uint8 {
    return TIPC_SERVICE_ADDR
}

function (mutable sa: &SockaddrTIPC).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.addr == nil {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_TIPC
    sa.raw.scope = sa.scope as int8
    sa.raw.addrtype = sa.addr.tipc_addrtype()
    sa.raw.addr = sa.addr.tipc_addr()
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_TIPC, nil)
}

// SockaddrL2TPIP implements the Sockaddr interface for IPPROTO_L2TP/AF_INET sockets.
export struct SockaddrL2TPIP {
    export addr: [byte; 4],
    export conn_id: uint32,
    raw: RawSockaddrL2TPIP,
}

function (mutable sa: &SockaddrL2TPIP).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_INET
    sa.raw.conn_id = sa.conn_id
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_L2_TPIP, nil)
}

// SockaddrL2TPIP6 implements the Sockaddr interface for IPPROTO_L2TP/AF_INET6 sockets.
export struct SockaddrL2TPIP6 {
    export addr: [byte; 16],
    export zone_id: uint32,
    export conn_id: uint32,
    raw: RawSockaddrL2TPIP6,
}

function (mutable sa: &SockaddrL2TPIP6).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_INET6
    sa.raw.conn_id = sa.conn_id
    sa.raw.scope_id = sa.zone_id
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_L2_TPIP6, nil)
}

// SockaddrIUCV implements the Sockaddr interface for AF_IUCV sockets.
export struct SockaddrIUCV {
    export user_id: string,
    export name: string,
    raw: RawSockaddrIUCV,
}

function (mutable sa: &SockaddrIUCV).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_IUCV
    for i in 0..<8 {
        sa.raw.nodeid[i] = ' '
        sa.raw.user_id[i] = ' '
        sa.raw.name[i] = ' '
    }
    if sa.user_id.length() > 8 or sa.name.length() > 8 {
        return (nil, 0, EINVAL)
    }
    for (i, b) in sa.user_id[..] as [byte] {
        sa.raw.user_id[i] = b as int8
    }
    for (i, b) in sa.name[..] as [byte] {
        sa.raw.name[i] = b as int8
    }
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_IUCV, nil)
}

export struct SockaddrNFC {
    export device_idx: uint32,
    export target_idx: uint32,
    export nfc_protocol: uint32,
    raw: RawSockaddrNFC,
}

function (mutable sa: &SockaddrNFC).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.sa_family = AF_NFC
    sa.raw.dev_idx = sa.device_idx
    sa.raw.target_idx = sa.target_idx
    sa.raw.nfc_protocol = sa.nfc_protocol
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_NFC, nil)
}

export struct SockaddrNFCLLCP {
    export device_idx: uint32,
    export target_idx: uint32,
    export nfc_protocol: uint32,
    export destination_sap: uint8,
    export source_sap: uint8,
    export service_name: string,
    raw: RawSockaddrNFCLLCP,
}

function (mutable sa: &SockaddrNFCLLCP).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.sa_family = AF_NFC
    sa.raw.dev_idx = sa.device_idx
    sa.raw.target_idx = sa.target_idx
    sa.raw.nfc_protocol = sa.nfc_protocol
    sa.raw.dsap = sa.destination_sap
    sa.raw.ssap = sa.source_sap
    if sa.service_name.length() > sa.raw.service_name.length() {
        return (nil, 0, EINVAL)
    }
    sa.raw.service_name[..].copy_from(sa.service_name)
    sa.raw.set_service_name_len(sa.service_name.length())
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_NFCLLCP, nil)
}

//x:linkname socket_protocol cmd/vendor/golang.org/x/sys/unix.socketProtocol
let socket_protocol = function(fd: integer) -> (integer, Error) {
    return getsockopt_int(fd, SOL_SOCKET, SO_PROTOCOL)
}

//x:linkname any_to_sockaddr cmd/vendor/golang.org/x/sys/unix.anyToSockaddr
function any_to_sockaddr(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_NETLINK => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrNetlink
            let mutable sa = &SockaddrNetlink {}
            sa.family = pp.family
            sa.pad = pp.pad
            sa.pid = pp.pid
            sa.groups = pp.groups
            return (sa, nil)
        }
        AF_PACKET => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrLinklayer
            let mutable sa = &SockaddrLinklayer {}
            sa.protocol = pp.protocol
            sa.ifindex = pp.ifindex as integer
            sa.hatype = pp.hatype
            sa.pkttype = pp.pkttype
            sa.halen = pp.halen
            sa.addr = pp.addr
            return (sa, nil)
        }
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            let mutable sa = &SockaddrUnix {}
            if pp.path[0] == 0 {
                pp.path[0] = '@'
            }
            let mutable n = 0
            while n < pp.path.length() and pp.path[n] != 0 {
                n += 1
            }
            sa.name = unsafe::slice((&pp.path[0]) as unsafe::Pointer as &byte, n) as string
            return (sa, nil)
        }
        AF_INET => {
            let (proto, err) = socket_protocol(fd)
            if err != nil {
                return (nil, err)
            }
            when proto is {
                IPPROTO_L2_TP => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrL2TPIP
                    let mutable sa = &SockaddrL2TPIP {}
                    sa.conn_id = pp.conn_id
                    sa.addr = pp.addr
                    return (sa, nil)
                }
                _ => {
                    let mutable pp = rsa as unsafe::Pointer as &RawSockaddrInet4
                    let mutable sa = &SockaddrInet4 {}
                    let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
                    sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
                    sa.addr = pp.addr
                    return (sa, nil)
                }
            }
        }
        AF_INET6 => {
            let (proto, err) = socket_protocol(fd)
            if err != nil {
                return (nil, err)
            }
            when proto is {
                IPPROTO_L2_TP => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrL2TPIP6
                    let mutable sa = &SockaddrL2TPIP6 {}
                    sa.conn_id = pp.conn_id
                    sa.zone_id = pp.scope_id
                    sa.addr = pp.addr
                    return (sa, nil)
                }
                _ => {
                    let mutable pp = rsa as unsafe::Pointer as &RawSockaddrInet6
                    let mutable sa = &SockaddrInet6 {}
                    let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
                    sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
                    sa.zone_id = pp.scope_id
                    sa.addr = pp.addr
                    return (sa, nil)
                }
            }
        }
        AF_VSOCK => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrVM
            let sa = &SockaddrVM { cid: pp.cid, port: pp.port, flags: pp.flags }
            return (sa, nil)
        }
        AF_BLUETOOTH => {
            let (proto, err) = socket_protocol(fd)
            if err != nil {
                return (nil, err)
            }
            when proto is {
                BTPROTO_L2_CAP => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrL2
                    let sa = &SockaddrL2 { psm: pp.psm, cid: pp.cid, addr: pp.bdaddr, addr_type: pp.bdaddr_type }
                    return (sa, nil)
                }
                BTPROTO_RFCOMM => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrRFCOMM
                    let sa = &SockaddrRFCOMM { channel: pp.channel, addr: pp.bdaddr }
                    return (sa, nil)
                }
            }
        }
        AF_XDP => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrXDP
            let sa = &SockaddrXDP { flags: pp.flags, ifindex: pp.ifindex, queue_id: pp.queue_id, shared_umem_fd: pp.shared_umem_fd }
            return (sa, nil)
        }
        AF_PPPOX => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrPPPoX
            if binary::big_endian.uint32(pp[2..<6]) != PX_PROTO_OE {
                return (nil, EINVAL)
            }
            let mutable sa = &SockaddrPPPoE { sid: binary::big_endian.uint16(pp[6..<8]), remote: pp[8..<14] }
            {
                let mutable i = 14
                while i < 14 + IFNAMSIZ {
                    if pp[i] == 0 {
                        sa.dev = pp[14..<i] as string
                        break
                    }
                    i += 1
                }
            }
            return (sa, nil)
        }
        AF_TIPC => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrTIPC
            let mutable sa = &SockaddrTIPC { scope: pp.scope as integer }
            when pp.addrtype is {
                TIPC_SERVICE_RANGE => {
                    sa.addr = (&pp.addr) as unsafe::Pointer as &TIPCServiceRange
                }
                TIPC_SERVICE_ADDR => {
                    sa.addr = (&pp.addr) as unsafe::Pointer as &TIPCServiceName
                }
                TIPC_SOCKET_ADDR => {
                    sa.addr = (&pp.addr) as unsafe::Pointer as &TIPCSocketAddr
                }
                _ => {
                    return (nil, EINVAL)
                }
            }
            return (sa, nil)
        }
        AF_IUCV => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrIUCV
            let mutable user: [byte; 8] = ([byte; 8])::zero()
            let mutable name: [byte; 8] = ([byte; 8])::zero()
            for i in 0..<8 {
                user[i] = pp.user_id[i] as byte
                name[i] = pp.name[i] as byte
            }
            let sa = &SockaddrIUCV { user_id: user[..] as string, name: name[..] as string }
            return (sa, nil)
        }
        AF_CAN => {
            let (proto, err) = socket_protocol(fd)
            if err != nil {
                return (nil, err)
            }
            let pp = rsa as unsafe::Pointer as &RawSockaddrCAN
            when proto is {
                CAN_J1939 => {
                    let mutable sa = &SockaddrCANJ1939 { ifindex: pp.ifindex as integer }
                    let mutable name = (&sa.name) as unsafe::Pointer as &[byte; 8]
                    for i in 0..<8 {
                        name[i] = pp.addr[i]
                    }
                    let mutable pgn = (&sa.pgn) as unsafe::Pointer as &[byte; 4]
                    for i in 0..<4 {
                        pgn[i] = pp.addr[i + 8]
                    }
                    let mutable addr = (&sa.addr) as unsafe::Pointer as &[byte; 1]
                    addr[0] = pp.addr[12]
                    return (sa, nil)
                }
                _ => {
                    let mutable sa = &SockaddrCAN { ifindex: pp.ifindex as integer }
                    let mutable rx = (&sa.rx_id) as unsafe::Pointer as &[byte; 4]
                    for i in 0..<4 {
                        rx[i] = pp.addr[i]
                    }
                    let mutable tx = (&sa.tx_id) as unsafe::Pointer as &[byte; 4]
                    for i in 0..<4 {
                        tx[i] = pp.addr[i + 4]
                    }
                    return (sa, nil)
                }
            }
        }
        AF_NFC => {
            let (proto, err) = socket_protocol(fd)
            if err != nil {
                return (nil, err)
            }
            when proto is {
                NFC_SOCKPROTO_RAW => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrNFC
                    let sa = &SockaddrNFC { device_idx: pp.dev_idx, target_idx: pp.target_idx, nfc_protocol: pp.nfc_protocol }
                    return (sa, nil)
                }
                NFC_SOCKPROTO_LLCP => {
                    let pp = rsa as unsafe::Pointer as &RawSockaddrNFCLLCP
                    if pp.service_name_len as uint64 > pp.service_name.length() as uint64 {
                        return (nil, EINVAL)
                    }
                    let sa = &SockaddrNFCLLCP {
                        device_idx: pp.dev_idx,
                        target_idx: pp.target_idx,
                        nfc_protocol: pp.nfc_protocol,
                        destination_sap: pp.dsap,
                        source_sap: pp.ssap,
                        service_name: pp.service_name[..<pp.service_name_len] as string,
                    }
                    return (sa, nil)
                }
                _ => {
                    return (nil, EINVAL)
                }
            }
        }
    }
    return (nil, EAFNOSUPPORT)
}

//x:linkname accept cmd/vendor/golang.org/x/sys/unix.Accept
export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept4_inner(fd, &rsa, &len, 0)
    if err != nil {
        return (nfd, sa, err)
    }
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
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

//x:linkname getsockname cmd/vendor/golang.org/x/sys/unix.Getsockname
export function getsockname(fd: integer) -> (Sockaddr, Error) {
    let sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    {
        err = getsockname_inner(fd, &rsa, &len)
        if err != nil {
            return (sa, err)
        }
    }
    return any_to_sockaddr(fd, &rsa)
}

//x:linkname getsockopt_ip_mreqn cmd/vendor/golang.org/x/sys/unix.GetsockoptIPMreqn
export function getsockopt_ip_mreqn(fd: integer, level: integer, opt: integer) -> (&IPMreqn, Error) {
    let mutable value = IPMreqn {}
    let mutable vallen = SIZEOF_IP_MREQN as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname getsockopt_ucred cmd/vendor/golang.org/x/sys/unix.GetsockoptUcred
export function getsockopt_ucred(fd: integer, level: integer, opt: integer) -> (&Ucred, Error) {
    let mutable value = Ucred {}
    let mutable vallen = SIZEOF_UCRED as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname getsockopt_tcp_info cmd/vendor/golang.org/x/sys/unix.GetsockoptTCPInfo
export function getsockopt_tcp_info(fd: integer, level: integer, opt: integer) -> (&TCPInfo, Error) {
    let mutable value = TCPInfo {}
    let mutable vallen = SIZEOF_TCP_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname getsockopt_tcpcc_vegas_info cmd/vendor/golang.org/x/sys/unix.GetsockoptTCPCCVegasInfo
// getsockopt_tcpcc_vegas_info returns algorithm specific congestion control information for a socket using the "vegas"
// algorithm.
// The socket's congestion control algorighm can be retrieved via `getsockopt_string` with the `TCP_CONGESTION` option:
// algo, err := unix.GetsockoptString(fd, unix.IPPROTO_TCP, unix.TCP_CONGESTION)
export function getsockopt_tcpcc_vegas_info(fd: integer, level: integer, opt: integer) -> (&TCPVegasInfo, Error) {
    let mutable value: [uint32; SIZEOF_TCPCC_INFO / 4] = ([uint32; 5])::zero()
    let mutable vallen = SIZEOF_TCPCC_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, &vallen)
    let out = (&value[0]) as unsafe::Pointer as &TCPVegasInfo
    return (out, err)
}

//x:linkname getsockopt_tcpccdctcp_info cmd/vendor/golang.org/x/sys/unix.GetsockoptTCPCCDCTCPInfo
// getsockopt_tcpccdctcp_info returns algorithm specific congestion control information for a socket using the "dctp"
// algorithm.
// The socket's congestion control algorighm can be retrieved via `getsockopt_string` with the `TCP_CONGESTION` option:
// algo, err := unix.GetsockoptString(fd, unix.IPPROTO_TCP, unix.TCP_CONGESTION)
export function getsockopt_tcpccdctcp_info(fd: integer, level: integer, opt: integer) -> (&TCPDCTCPInfo, Error) {
    let mutable value: [uint32; SIZEOF_TCPCC_INFO / 4] = ([uint32; 5])::zero()
    let mutable vallen = SIZEOF_TCPCC_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, &vallen)
    let out = (&value[0]) as unsafe::Pointer as &TCPDCTCPInfo
    return (out, err)
}

//x:linkname getsockopt_tcpccbbr_info cmd/vendor/golang.org/x/sys/unix.GetsockoptTCPCCBBRInfo
// getsockopt_tcpccbbr_info returns algorithm specific congestion control information for a socket using the "bbr"
// algorithm.
// The socket's congestion control algorighm can be retrieved via `getsockopt_string` with the `TCP_CONGESTION` option:
// algo, err := unix.GetsockoptString(fd, unix.IPPROTO_TCP, unix.TCP_CONGESTION)
export function getsockopt_tcpccbbr_info(fd: integer, level: integer, opt: integer) -> (&TCPBBRInfo, Error) {
    let mutable value: [uint32; SIZEOF_TCPCC_INFO / 4] = ([uint32; 5])::zero()
    let mutable vallen = SIZEOF_TCPCC_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, &vallen)
    let out = (&value[0]) as unsafe::Pointer as &TCPBBRInfo
    return (out, err)
}

//x:linkname getsockopt_string cmd/vendor/golang.org/x/sys/unix.GetsockoptString
// getsockopt_string returns the string value of the socket option opt for the
// socket associated with fd at the given socket level.
export function getsockopt_string(fd: integer, level: integer, opt: integer) -> (string, Error) {
    let mutable buf = ([byte])::with_length(256)
    let mutable vallen = buf.length() as Socklen
    let mutable err = getsockopt(fd, level, opt, (&buf[0]) as unsafe::Pointer, &vallen)
    if err != nil {
        if err == ERANGE {
            buf = ([byte])::with_length(vallen)
            err = getsockopt(fd, level, opt, (&buf[0]) as unsafe::Pointer, &vallen)
        }
        if err != nil {
            return ("", err)
        }
    }
    return (byte_slice_to_string(buf[..<vallen]), nil)
}

//x:linkname getsockopt_tpacket_stats cmd/vendor/golang.org/x/sys/unix.GetsockoptTpacketStats
export function getsockopt_tpacket_stats(fd: integer, level: integer, opt: integer) -> (&TpacketStats, Error) {
    let mutable value = TpacketStats {}
    let mutable vallen = SIZEOF_TPACKET_STATS as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname getsockopt_tpacket_stats_v3 cmd/vendor/golang.org/x/sys/unix.GetsockoptTpacketStatsV3
export function getsockopt_tpacket_stats_v3(fd: integer, level: integer, opt: integer) -> (&TpacketStatsV3, Error) {
    let mutable value = TpacketStatsV3 {}
    let mutable vallen = SIZEOF_TPACKET_STATS_V3 as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//x:linkname setsockopt_ip_mreqn cmd/vendor/golang.org/x/sys/unix.SetsockoptIPMreqn
export function setsockopt_ip_mreqn(fd: integer, level: integer, opt: integer, mreq: &IPMreqn) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, unsafe::sizeof(*mreq))
}

//x:linkname setsockopt_packet_mreq cmd/vendor/golang.org/x/sys/unix.SetsockoptPacketMreq
export function setsockopt_packet_mreq(fd: integer, level: integer, opt: integer, mreq: &PacketMreq) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, unsafe::sizeof(*mreq))
}

//x:linkname setsockopt_sock_fprog cmd/vendor/golang.org/x/sys/unix.SetsockoptSockFprog
// setsockopt_sock_fprog attaches a classic BPF or an extended BPF program to a
// socket to filter incoming packets.  See 'man 7 socket' for usage information.
export function setsockopt_sock_fprog(fd: integer, level: integer, opt: integer, fprog: &SockFprog) -> Error {
    return setsockopt(fd, level, opt, fprog as unsafe::Pointer, unsafe::sizeof(*fprog))
}

//x:linkname setsockopt_can_raw_filter cmd/vendor/golang.org/x/sys/unix.SetsockoptCanRawFilter
export function setsockopt_can_raw_filter(fd: integer, level: integer, opt: integer, mutable filter: [CanFilter]) -> Error {
    let mutable p: unsafe::Pointer = nil
    if filter.length() > 0 {
        p = (&filter[0]) as unsafe::Pointer
    }
    return setsockopt(fd, level, opt, p, (filter.length() * SIZEOF_CAN_FILTER) as uintptr)
}

//x:linkname setsockopt_tpacket_req cmd/vendor/golang.org/x/sys/unix.SetsockoptTpacketReq
export function setsockopt_tpacket_req(fd: integer, level: integer, opt: integer, tp: &TpacketReq) -> Error {
    return setsockopt(fd, level, opt, tp as unsafe::Pointer, unsafe::sizeof(*tp))
}

//x:linkname setsockopt_tpacket_req3 cmd/vendor/golang.org/x/sys/unix.SetsockoptTpacketReq3
export function setsockopt_tpacket_req3(fd: integer, level: integer, opt: integer, tp: &TpacketReq3) -> Error {
    return setsockopt(fd, level, opt, tp as unsafe::Pointer, unsafe::sizeof(*tp))
}

//x:linkname setsockopt_tcp_repair_opt cmd/vendor/golang.org/x/sys/unix.SetsockoptTCPRepairOpt
export function setsockopt_tcp_repair_opt(fd: integer, level: integer, opt: integer, mutable o: [TCPRepairOpt]) -> Error {
    if o.length() == 0 {
        return EINVAL
    }
    return setsockopt(fd, level, opt, (&o[0]) as unsafe::Pointer, (SIZEOF_TCP_REPAIR_OPT * o.length()) as uintptr)
}

//x:linkname setsockopt_tcpmd5_sig cmd/vendor/golang.org/x/sys/unix.SetsockoptTCPMD5Sig
export function setsockopt_tcpmd5_sig(fd: integer, level: integer, opt: integer, s: &TCPMD5Sig) -> Error {
    return setsockopt(fd, level, opt, s as unsafe::Pointer, unsafe::sizeof(*s))
}

//x:linkname keyctl_string cmd/vendor/golang.org/x/sys/unix.KeyctlString
// keyctl_string calls keyctl commands which return a string.
// These commands are KEYCTL_DESCRIBE and KEYCTL_GET_SECURITY.
export function keyctl_string(cmd: integer, id: integer) -> (string, Error) {
    let mutable buffer: [byte] = nil
    loop {
        let (length, err) = keyctl_buffer(cmd, id, buffer, 0)
        if err != nil {
            return ("", err)
        }
        if length <= buffer.length() {
            return (buffer[..<length - 1] as string, nil)
        }
        buffer = ([byte])::with_length(length)
    }
}

//x:linkname keyctl_get_keyring_id cmd/vendor/golang.org/x/sys/unix.KeyctlGetKeyringID
// keyctl_get_keyring_id implements the KEYCTL_GET_KEYRING_ID command.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_get_keyring_ID.3.html
export function keyctl_get_keyring_id(id: integer, create: boolean) -> (integer, Error) {
    let mutable create_int = 0
    if create {
        create_int = 1
    }
    return keyctl_int(KEYCTL_GET_KEYRING_ID, id, create_int, 0, 0)
}

//x:linkname keyctl_setperm cmd/vendor/golang.org/x/sys/unix.KeyctlSetperm
// keyctl_setperm implements the KEYCTL_SETPERM command. The perm value is the
// key handle permission mask as described in the "keyctl setperm" section of
// http://man7.org/linux/man-pages/man1/keyctl.1.html.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_setperm.3.html
export function keyctl_setperm(id: integer, perm: uint32) -> Error {
    let (_, err) = keyctl_int(KEYCTL_SETPERM, id, perm as integer, 0, 0)
    return err
}

//x:linkname keyctl_join_session_keyring cmd/vendor/golang.org/x/sys/unix.KeyctlJoinSessionKeyring
// keyctl_join_session_keyring implements the KEYCTL_JOIN_SESSION_KEYRING command.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_join_session_keyring.3.html
export function keyctl_join_session_keyring(name: string) -> (integer, Error) {
    return keyctl_join(KEYCTL_JOIN_SESSION_KEYRING, name)
}

//x:linkname keyctl_search cmd/vendor/golang.org/x/sys/unix.KeyctlSearch
// keyctl_search implements the KEYCTL_SEARCH command.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_search.3.html
export function keyctl_search(ringid: integer, key_type: string, description: string, dest_ringid: integer) -> (integer, Error) {
    return keyctl_search_inner(KEYCTL_SEARCH, ringid, key_type, description, dest_ringid)
}

//x:linkname keyctl_instantiate_iov cmd/vendor/golang.org/x/sys/unix.KeyctlInstantiateIOV
// keyctl_instantiate_iov implements the KEYCTL_INSTANTIATE_IOV command. This
// command is similar to KEYCTL_INSTANTIATE, except that the payload is a slice
// of Iovec (each of which represents a buffer) instead of a single buffer.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_instantiate_iov.3.html
export function keyctl_instantiate_iov(id: integer, payload: [Iovec], ringid: integer) -> Error {
    return keyctl_iov(KEYCTL_INSTANTIATE_IOV, id, payload, ringid)
}

//x:linkname keyctl_dh_compute cmd/vendor/golang.org/x/sys/unix.KeyctlDHCompute
// keyctl_dh_compute implements the KEYCTL_DH_COMPUTE command. This command
// computes a Diffie-Hellman shared secret based on the provide params. The
// secret is written to the provided buffer and the returned size is the number
// of bytes written (returning an error if there is insufficient space in the
// buffer). If a nil buffer is passed in, this function returns the minimum
// buffer length needed to store the appropriate data. Note that this differs
// from KEYCTL_READ's behavior which always returns the requested payload size.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_dh_compute.3.html
export function keyctl_dh_compute(params: &KeyctlDHParams, buffer: [byte]) -> (integer, Error) {
    return keyctl_dh(KEYCTL_DH_COMPUTE, params, buffer)
}

//x:linkname keyctl_restrict_keyring cmd/vendor/golang.org/x/sys/unix.KeyctlRestrictKeyring
// keyctl_restrict_keyring implements the KEYCTL_RESTRICT_KEYRING command. This
// command limits the set of keys that can be linked to the keyring, regardless
// of keyring permissions. The command requires the "setattr" permission.
// When called with an empty keyType the command locks the keyring, preventing
// any further keys from being linked to the keyring.
// The "asymmetric" keyType defines restrictions requiring key payloads to be
// DER encoded X.509 certificates signed by keys in another keyring. Restrictions
// for "asymmetric" include "builtin_trusted", "builtin_and_secondary_trusted",
// "key_or_keyring:<key>", and "key_or_keyring:<key>:chain".
// As of Linux 4.12, only the "asymmetric" keyType defines type-specific
// restrictions.
// See the full documentation at:
// http://man7.org/linux/man-pages/man3/keyctl_restrict_keyring.3.html
// http://man7.org/linux/man-pages/man2/keyctl.2.html
export function keyctl_restrict_keyring(ringid: integer, key_type: string, restriction: string) -> Error {
    if key_type == "" {
        return keyctl_restrict_keyring_inner(KEYCTL_RESTRICT_KEYRING, ringid)
    }
    return keyctl_restrict_keyring_by_type(KEYCTL_RESTRICT_KEYRING, ringid, key_type, restriction)
}

//x:linkname recvmsg_raw cmd/vendor/golang.org/x/sys/unix.recvmsgRaw
function recvmsg_raw(fd: integer, mutable iov: [Iovec], mutable oob: [byte], flags: integer, rsa: &RawSockaddrAny) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = rsa as unsafe::Pointer as &byte
    msg.namelen = SIZEOF_SOCKADDR_ANY as uint32
    let mutable dummy: byte = 0
    if oob.length() > 0 {
        if empty_iovecs(iov) {
            let mutable sock_type: integer = 0
            (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
            if err != nil {
                return (n, oobn, recvflags, err)
            }
            if sock_type != SOCK_DGRAM {
                let mutable iova: [Iovec; 1] = ([Iovec; 1])::zero()
                iova[0].base = &dummy
                iova[0].set_len(1)
                iov = iova[..]
            }
        }
        msg.control = &oob[0]
        msg.set_controllen(oob.length())
    }
    if iov.length() > 0 {
        msg.iov = &iov[0]
        msg.set_iovlen(iov.length())
    }
    {
        (n, err) = recvmsg_inner(fd, &msg, flags)
        if err != nil {
            return (n, oobn, recvflags, err)
        }
    }
    oobn = msg.controllen as integer
    recvflags = msg.flags as integer
    return (n, oobn, recvflags, err)
}

//x:linkname sendmsg_n_inner cmd/vendor/golang.org/x/sys/unix.sendmsgN
function sendmsg_n_inner(fd: integer, mutable iov: [Iovec], mutable oob: [byte], ptr: unsafe::Pointer, salen: Socklen, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = ptr as &byte
    msg.namelen = salen as uint32
    let mutable dummy: byte = 0
    let mutable empty: boolean = false
    if oob.length() > 0 {
        empty = empty_iovecs(iov)
        if empty {
            let mutable sock_type: integer = 0
            (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
            if err != nil {
                return (0, err)
            }
            if sock_type != SOCK_DGRAM {
                let mutable iova: [Iovec; 1] = ([Iovec; 1])::zero()
                iova[0].base = &dummy
                iova[0].set_len(1)
                iov = iova[..]
            }
        }
        msg.control = &oob[0]
        msg.set_controllen(oob.length())
    }
    if iov.length() > 0 {
        msg.iov = &iov[0]
        msg.set_iovlen(iov.length())
    }
    {
        (n, err) = sendmsg_inner(fd, &msg, flags)
        if err != nil {
            return (0, err)
        }
    }
    if oob.length() > 0 and empty {
        n = 0
    }
    return (n, nil)
}

//x:linkname bind_to_device cmd/vendor/golang.org/x/sys/unix.BindToDevice
// bind_to_device binds the socket associated with fd to device.
export function bind_to_device(fd: integer, device: string) -> Error {
    return setsockopt_string(fd, SOL_SOCKET, SO_BINDTODEVICE, device)
}

//x:linkname ptrace_peek cmd/vendor/golang.org/x/sys/unix.ptracePeek
function ptrace_peek(req: integer, pid: integer, addr: uintptr, mutable out: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
    let mutable n = 0
    if addr % SIZEOF_PTR != 0 {
        err = ptrace_ptr(req, pid, addr - addr % SIZEOF_PTR, (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        n += out.copy_from(buf[addr % SIZEOF_PTR..])
        out = out[n..]
    }
    while out.length() > 0 {
        err = ptrace_ptr(req, pid, addr + (n as uintptr), (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (n, err)
        }
        let copied = out.copy_from(buf[0..])
        n += copied
        out = out[copied..]
    }
    return (n, nil)
}

//x:linkname ptrace_peek_text cmd/vendor/golang.org/x/sys/unix.PtracePeekText
export function ptrace_peek_text(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(PTRACE_PEEKTEXT, pid, addr, out)
}

//x:linkname ptrace_peek_data cmd/vendor/golang.org/x/sys/unix.PtracePeekData
export function ptrace_peek_data(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(PTRACE_PEEKDATA, pid, addr, out)
}

//x:linkname ptrace_peek_user cmd/vendor/golang.org/x/sys/unix.PtracePeekUser
export function ptrace_peek_user(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(PTRACE_PEEKUSR, pid, addr, out)
}

//x:linkname ptrace_poke cmd/vendor/golang.org/x/sys/unix.ptracePoke
function ptrace_poke(poke_req: integer, peek_req: integer, pid: integer, addr: uintptr, mutable data: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n = 0
    if addr % SIZEOF_PTR != 0 {
        let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
        err = ptrace_ptr(peek_req, pid, addr - addr % SIZEOF_PTR, (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        n += buf[addr % SIZEOF_PTR..].copy_from(data)
        let word = *((&buf[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr - addr % SIZEOF_PTR, word)
        if err != nil {
            return (0, err)
        }
        data = data[n..]
    }
    while data.length() > SIZEOF_PTR {
        let word = *((&data[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr + (n as uintptr), word)
        if err != nil {
            return (n, err)
        }
        n += SIZEOF_PTR
        data = data[SIZEOF_PTR..]
    }
    if data.length() > 0 {
        let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
        err = ptrace_ptr(peek_req, pid, addr + (n as uintptr), (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (n, err)
        }
        buf[0..].copy_from(data)
        let word = *((&buf[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr + (n as uintptr), word)
        if err != nil {
            return (n, err)
        }
        n += data.length()
    }
    return (n, nil)
}

//x:linkname ptrace_poke_text cmd/vendor/golang.org/x/sys/unix.PtracePokeText
export function ptrace_poke_text(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(PTRACE_POKETEXT, PTRACE_PEEKTEXT, pid, addr, data)
}

//x:linkname ptrace_poke_data cmd/vendor/golang.org/x/sys/unix.PtracePokeData
export function ptrace_poke_data(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(PTRACE_POKEDATA, PTRACE_PEEKDATA, pid, addr, data)
}

//x:linkname ptrace_poke_user cmd/vendor/golang.org/x/sys/unix.PtracePokeUser
export function ptrace_poke_user(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(PTRACE_POKEUSR, PTRACE_PEEKUSR, pid, addr, data)
}

// ELF_NT_PRSTATUS is a copy of the debug/elf.NT_PRSTATUS constant so
// x/sys/unix doesn't need to depend on debug/elf and thus
// compress/zlib, debug/dwarf, and other packages.
const ELF_NT_PRSTATUS = 1

//x:linkname ptrace_get_regs cmd/vendor/golang.org/x/sys/unix.PtraceGetRegs
export function ptrace_get_regs(pid: integer, regsout: &PtraceRegs) -> Error {
    let mutable iov = Iovec {}
    iov.base = regsout as unsafe::Pointer as &byte
    iov.set_len(unsafe::sizeof(*regsout) as integer)
    return ptrace_ptr(PTRACE_GETREGSET, pid, ELF_NT_PRSTATUS as uintptr, (&iov) as unsafe::Pointer)
}

//x:linkname ptrace_set_regs cmd/vendor/golang.org/x/sys/unix.PtraceSetRegs
export function ptrace_set_regs(pid: integer, regs: &PtraceRegs) -> Error {
    let mutable iov = Iovec {}
    iov.base = regs as unsafe::Pointer as &byte
    iov.set_len(unsafe::sizeof(*regs) as integer)
    return ptrace_ptr(PTRACE_SETREGSET, pid, ELF_NT_PRSTATUS as uintptr, (&iov) as unsafe::Pointer)
}

//x:linkname ptrace_set_options cmd/vendor/golang.org/x/sys/unix.PtraceSetOptions
export function ptrace_set_options(pid: integer, options: integer) -> Error {
    return ptrace(PTRACE_SETOPTIONS, pid, 0, options as uintptr)
}

//x:linkname ptrace_get_event_msg cmd/vendor/golang.org/x/sys/unix.PtraceGetEventMsg
export function ptrace_get_event_msg(pid: integer) -> (uint, Error) {
    let mutable msg: uint = 0
    let mutable err: Error = nil
    let mutable data: C_long = 0
    err = ptrace_ptr(PTRACE_GETEVENTMSG, pid, 0, (&data) as unsafe::Pointer)
    msg = data as uint
    return (msg, err)
}

//x:linkname ptrace_cont cmd/vendor/golang.org/x/sys/unix.PtraceCont
export function ptrace_cont(pid: integer, signal: integer) -> Error {
    return ptrace(PTRACE_CONT, pid, 0, signal as uintptr)
}

//x:linkname ptrace_syscall cmd/vendor/golang.org/x/sys/unix.PtraceSyscall
export function ptrace_syscall(pid: integer, signal: integer) -> Error {
    return ptrace(PTRACE_SYSCALL, pid, 0, signal as uintptr)
}

//x:linkname ptrace_single_step cmd/vendor/golang.org/x/sys/unix.PtraceSingleStep
export function ptrace_single_step(pid: integer) -> Error {
    return ptrace(PTRACE_SINGLESTEP, pid, 0, 0)
}

//x:linkname ptrace_interrupt cmd/vendor/golang.org/x/sys/unix.PtraceInterrupt
export function ptrace_interrupt(pid: integer) -> Error {
    return ptrace(PTRACE_INTERRUPT, pid, 0, 0)
}

//x:linkname ptrace_attach cmd/vendor/golang.org/x/sys/unix.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace(PTRACE_ATTACH, pid, 0, 0)
}

//x:linkname ptrace_seize cmd/vendor/golang.org/x/sys/unix.PtraceSeize
export function ptrace_seize(pid: integer) -> Error {
    return ptrace(PTRACE_SEIZE, pid, 0, 0)
}

//x:linkname ptrace_detach cmd/vendor/golang.org/x/sys/unix.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace(PTRACE_DETACH, pid, 0, 0)
}

//x:linkname reboot cmd/vendor/golang.org/x/sys/unix.Reboot
export function reboot(cmd: integer) -> Error {
    return reboot_inner(LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, cmd, "")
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
    let (reclen, ok) = dirent_reclen(buf)
    if not ok {
        return (0, false)
    }
    return (reclen - (unsafe::offsetof(Dirent {}.name) as uint64), true)
}

//x:linkname mount cmd/vendor/golang.org/x/sys/unix.Mount
export function mount(source: string, target: string, fstype: string, flags: uintptr, data: string) -> Error {
    let mutable err: Error = nil
    if data == "" {
        return mount_inner(source, target, fstype, flags, nil)
    }
    let (datap, _re_3_1) = byte_ptr_from_string(data)
    err = _re_3_1
    if err != nil {
        return err
    }
    return mount_inner(source, target, fstype, flags, datap)
}

//x:linkname mount_setattr cmd/vendor/golang.org/x/sys/unix.MountSetattr
// mount_setattr is a wrapper for mount_setattr(2).
// https://man7.org/linux/man-pages/man2/mount_setattr.2.html
// Requires kernel >= 5.12.
export function mount_setattr(dirfd: integer, pathname: string, flags: uint, attr: &MountAttr) -> Error {
    return mount_setattr_inner(dirfd, pathname, flags, attr, unsafe::sizeof(*attr))
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

//x:linkname dup2 cmd/vendor/golang.org/x/sys/unix.Dup2
export function dup2(oldfd: integer, newfd: integer) -> Error {
    return dup3(oldfd, newfd, 0)
}

//x:linkname fsconfig_common cmd/vendor/golang.org/x/sys/unix.fsconfigCommon
function fsconfig_common(fd: integer, cmd: uint, key: string, value: &byte, aux: integer) -> Error {
    let mutable err: Error = nil
    let mutable keyp: &byte = nil
    {
        (keyp, err) = byte_ptr_from_string(key)
        if err != nil {
            return err
        }
    }
    return fsconfig(fd, cmd, keyp, value, aux)
}

//x:linkname fsconfig_set_flag cmd/vendor/golang.org/x/sys/unix.FsconfigSetFlag
// fsconfig_set_flag is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_FLAG.
// fd is the filesystem context to act upon.
// key the parameter key to set.
export function fsconfig_set_flag(fd: integer, key: string) -> Error {
    return fsconfig_common(fd, FSCONFIG_SET_FLAG, key, nil, 0)
}

//x:linkname fsconfig_set_string cmd/vendor/golang.org/x/sys/unix.FsconfigSetString
// fsconfig_set_string is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_STRING.
// fd is the filesystem context to act upon.
// key the parameter key to set.
// value is the parameter value to set.
export function fsconfig_set_string(fd: integer, key: string, value: string) -> Error {
    let mutable err: Error = nil
    let mutable valuep: &byte = nil
    {
        (valuep, err) = byte_ptr_from_string(value)
        if err != nil {
            return err
        }
    }
    return fsconfig_common(fd, FSCONFIG_SET_STRING, key, valuep, 0)
}

//x:linkname fsconfig_set_binary cmd/vendor/golang.org/x/sys/unix.FsconfigSetBinary
// fsconfig_set_binary is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_BINARY.
// fd is the filesystem context to act upon.
// key the parameter key to set.
// value is the parameter value to set.
export function fsconfig_set_binary(fd: integer, key: string, mutable value: [byte]) -> Error {
    if value.length() == 0 {
        return EINVAL
    }
    return fsconfig_common(fd, FSCONFIG_SET_BINARY, key, &value[0], value.length())
}

//x:linkname fsconfig_set_path cmd/vendor/golang.org/x/sys/unix.FsconfigSetPath
// fsconfig_set_path is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_PATH.
// fd is the filesystem context to act upon.
// key the parameter key to set.
// path is a non-empty path for specified key.
// atfd is a file descriptor at which to start lookup from or AT_FDCWD.
export function fsconfig_set_path(fd: integer, key: string, path: string, atfd: integer) -> Error {
    let mutable err: Error = nil
    let mutable valuep: &byte = nil
    {
        (valuep, err) = byte_ptr_from_string(path)
        if err != nil {
            return err
        }
    }
    return fsconfig_common(fd, FSCONFIG_SET_PATH, key, valuep, atfd)
}

//x:linkname fsconfig_set_path_empty cmd/vendor/golang.org/x/sys/unix.FsconfigSetPathEmpty
// fsconfig_set_path_empty is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_PATH_EMPTY. The same as
// FconfigSetPath but with AT_PATH_EMPTY implied.
export function fsconfig_set_path_empty(fd: integer, key: string, path: string, atfd: integer) -> Error {
    let mutable err: Error = nil
    let mutable valuep: &byte = nil
    {
        (valuep, err) = byte_ptr_from_string(path)
        if err != nil {
            return err
        }
    }
    return fsconfig_common(fd, FSCONFIG_SET_PATH_EMPTY, key, valuep, atfd)
}

//x:linkname fsconfig_set_fd cmd/vendor/golang.org/x/sys/unix.FsconfigSetFd
// fsconfig_set_fd is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_SET_FD.
// fd is the filesystem context to act upon.
// key the parameter key to set.
// value is a file descriptor to be assigned to specified key.
export function fsconfig_set_fd(fd: integer, key: string, value: integer) -> Error {
    return fsconfig_common(fd, FSCONFIG_SET_FD, key, nil, value)
}

//x:linkname fsconfig_create cmd/vendor/golang.org/x/sys/unix.FsconfigCreate
// fsconfig_create is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_CMD_CREATE.
// fd is the filesystem context to act upon.
export function fsconfig_create(fd: integer) -> Error {
    return fsconfig(fd, FSCONFIG_CMD_CREATE, nil, nil, 0)
}

//x:linkname fsconfig_reconfigure cmd/vendor/golang.org/x/sys/unix.FsconfigReconfigure
// fsconfig_reconfigure is equivalent to fsconfig(2) called
// with cmd == FSCONFIG_CMD_RECONFIGURE.
// fd is the filesystem context to act upon.
export function fsconfig_reconfigure(fd: integer) -> Error {
    return fsconfig(fd, FSCONFIG_CMD_RECONFIGURE, nil, nil, 0)
}

//x:linkname getpgrp cmd/vendor/golang.org/x/sys/unix.Getpgrp
export function getpgrp() -> integer {
    let mutable pid: integer = 0
    (pid, _) = getpgid(0)
    return pid
}

//x:linkname getrandom cmd/vendor/golang.org/x/sys/unix.Getrandom
export function getrandom(mutable buf: [byte], flags: integer) -> (integer, Error) {
    let (vdso_ret, supported) = vgetrandom(buf, flags as uint32)
    if supported {
        if vdso_ret < 0 {
            return (0, errno_err((-vdso_ret) as syscall_pkg::Errno))
        }
        return (vdso_ret, nil)
    }
    let mutable p: &byte = nil
    if buf.length() > 0 {
        p = &buf[0]
    }
    let (r, _, e) = syscall(SYS_GETRANDOM, p as unsafe::Pointer as uintptr, buf.length() as uintptr, flags as uintptr)
    if e != 0 {
        return (0, errno_err(e))
    }
    return (r as integer, nil)
}

//x:linkname syscall_prlimit syscall.prlimit
extern function syscall_prlimit(pid: integer, resource: integer, newlimit: &syscall_pkg::Rlimit, old: &syscall_pkg::Rlimit) -> Error

//x:linkname prlimit cmd/vendor/golang.org/x/sys/unix.Prlimit
export function prlimit(pid: integer, resource: integer, newlimit: &Rlimit, old: &Rlimit) -> Error {
    return syscall_prlimit(pid, resource, newlimit as &syscall_pkg::Rlimit, old as &syscall_pkg::Rlimit)
}

//x:linkname prctl_ret_int cmd/vendor/golang.org/x/sys/unix.PrctlRetInt
// prctl_ret_int performs a prctl operation specified by option and further
// optional arguments arg2 through arg5 depending on option. It returns a
// non-negative integer that is returned by the prctl syscall.
export function prctl_ret_int(option: integer, arg2: uintptr, arg3: uintptr, arg4: uintptr, arg5: uintptr) -> (integer, Error) {
    let (ret, _, err) = syscall6(SYS_PRCTL, option as uintptr, arg2 as uintptr, arg3 as uintptr, arg4 as uintptr, arg5 as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (ret as integer, nil)
}

//x:linkname setuid cmd/vendor/golang.org/x/sys/unix.Setuid
export function setuid(uid: integer) -> Error {
    return syscall_pkg::setuid(uid)
}

//x:linkname setgid cmd/vendor/golang.org/x/sys/unix.Setgid
export function setgid(gid: integer) -> Error {
    return syscall_pkg::setgid(gid)
}

//x:linkname setreuid cmd/vendor/golang.org/x/sys/unix.Setreuid
export function setreuid(ruid: integer, euid: integer) -> Error {
    return syscall_pkg::setreuid(ruid, euid)
}

//x:linkname setregid cmd/vendor/golang.org/x/sys/unix.Setregid
export function setregid(rgid: integer, egid: integer) -> Error {
    return syscall_pkg::setregid(rgid, egid)
}

//x:linkname setresuid cmd/vendor/golang.org/x/sys/unix.Setresuid
export function setresuid(ruid: integer, euid: integer, suid: integer) -> Error {
    return syscall_pkg::setresuid(ruid, euid, suid)
}

//x:linkname setresgid cmd/vendor/golang.org/x/sys/unix.Setresgid
export function setresgid(rgid: integer, egid: integer, sgid: integer) -> Error {
    return syscall_pkg::setresgid(rgid, egid, sgid)
}

//x:linkname setfsgid_ret_gid cmd/vendor/golang.org/x/sys/unix.SetfsgidRetGid
// setfsgid_ret_gid sets fsgid for current thread and returns previous fsgid set.
// setfsgid(2) will return a non-nil error only if its caller lacks CAP_SETUID capability.
// If the call fails due to other reasons, current fsgid will be returned.
export function setfsgid_ret_gid(gid: integer) -> (integer, Error) {
    return setfsgid_inner(gid)
}

//x:linkname setfsuid_ret_uid cmd/vendor/golang.org/x/sys/unix.SetfsuidRetUid
// setfsuid_ret_uid sets fsuid for current thread and returns previous fsuid set.
// setfsgid(2) will return a non-nil error only if its caller lacks CAP_SETUID capability
// If the call fails due to other reasons, current fsuid will be returned.
export function setfsuid_ret_uid(uid: integer) -> (integer, Error) {
    return setfsuid_inner(uid)
}

//x:linkname setfsgid cmd/vendor/golang.org/x/sys/unix.Setfsgid
export function setfsgid(gid: integer) -> Error {
    let (_, err) = setfsgid_inner(gid)
    return err
}

//x:linkname setfsuid cmd/vendor/golang.org/x/sys/unix.Setfsuid
export function setfsuid(uid: integer) -> Error {
    let (_, err) = setfsuid_inner(uid)
    return err
}

//x:linkname signalfd cmd/vendor/golang.org/x/sys/unix.Signalfd
export function signalfd(fd: integer, sigmask: &Sigset_t, flags: integer) -> (integer, Error) {
    return signalfd_inner(fd, sigmask, C_NSIG / 8, flags)
}

// offs2lohi splits offs into its low and high order bits.
function offs2lohi(offs: int64) -> (uintptr, uintptr) {
    const LONG_BITS = SIZEOF_LONG * 8
    return (offs as uintptr, ((offs as uint64) >> (LONG_BITS - 1) >> 1) as uintptr)
}

//x:linkname preadv_inner cmd/vendor/golang.org/x/sys/unix.preadv
function preadv_inner(fd: integer, iovecs: [Iovec], offset: int64) -> (integer, Error) {
    let (lo, hi) = offs2lohi(offset)
    return preadv_syscall(fd, iovecs, lo, hi)
}

//x:linkname preadv2 cmd/vendor/golang.org/x/sys/unix.Preadv2
export function preadv2(fd: integer, iovs: [[byte]], offset: int64, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    let (lo, hi) = offs2lohi(offset)
    (n, err) = preadv2_syscall(fd, iovecs, lo, hi, flags)
    readv_race_detect(iovecs, n, err)
    return (n, err)
}

//x:linkname pwritev_inner cmd/vendor/golang.org/x/sys/unix.pwritev
function pwritev_inner(fd: integer, iovecs: [Iovec], offset: int64) -> (integer, Error) {
    let (lo, hi) = offs2lohi(offset)
    return pwritev_syscall(fd, iovecs, lo, hi)
}

//x:linkname pwritev2 cmd/vendor/golang.org/x/sys/unix.Pwritev2
export function pwritev2(fd: integer, iovs: [[byte]], offset: int64, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    let (lo, hi) = offs2lohi(offset)
    (n, err) = pwritev2_syscall(fd, iovecs, lo, hi, flags)
    writev_race_detect(iovecs, n)
    return (n, err)
}

const MREMAP_FIXED_inner = MREMAP_FIXED

const MREMAP_DONTUNMAP_inner = MREMAP_DONTUNMAP

const MREMAP_MAYMOVE_inner = MREMAP_MAYMOVE

//x:linkname vmsplice cmd/vendor/golang.org/x/sys/unix.Vmsplice
// vmsplice splices user pages from a slice of Iovecs into a pipe specified by fd,
// using the specified flags.
export function vmsplice(fd: integer, mutable iovs: [Iovec], flags: integer) -> (integer, Error) {
    let mutable p: unsafe::Pointer = nil
    if iovs.length() > 0 {
        p = (&iovs[0]) as unsafe::Pointer
    }
    let (n, _, errno) = syscall6(SYS_VMSPLICE, fd as uintptr, p as uintptr, iovs.length() as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return (0, errno as syscall_pkg::Errno)
    }
    return (n as integer, nil)
}

//x:linkname is_group_member cmd/vendor/golang.org/x/sys/unix.isGroupMember
function is_group_member(gid: integer) -> boolean {
    let (groups, err) = getgroups()
    if err != nil {
        return false
    }
    return slices::contains(groups, gid)
}

//x:linkname is_cap_dac_override_set cmd/vendor/golang.org/x/sys/unix.isCapDacOverrideSet
function is_cap_dac_override_set() -> boolean {
    let mutable hdr = CapUserHeader { version: LINUX_CAPABILITY_VERSION_3 }
    let mutable data = ([CapUserData; 2])::zero()
    let err = capget(&hdr, &data[0])
    return err == nil and data[0].effective & (1 << CAP_DAC_OVERRIDE) != 0
}

//x:linkname faccessat cmd/vendor/golang.org/x/sys/unix.Faccessat
export function faccessat(dirfd: integer, path: string, mutable mode: uint32, flags: integer) -> Error {
    if flags == 0 {
        return faccessat_inner(dirfd, path, mode)
    }
    {
        let err = faccessat2(dirfd, path, mode, flags)
        if err != ENOSYS and err != EPERM {
            return err
        }
    }
    if flags & ~(AT_SYMLINK_NOFOLLOW | AT_EACCESS) != 0 {
        return EINVAL
    }
    let mutable st = Stat_t {}
    {
        let err = fstatat(dirfd, path, &st, flags & AT_SYMLINK_NOFOLLOW)
        if err != nil {
            return err
        }
    }
    mode &= 7
    if mode == 0 {
        return nil
    }
    let mutable uid: integer = 0
    if flags & AT_EACCESS != 0 {
        uid = geteuid()
        if uid != 0 and is_cap_dac_override_set() {
            uid = 0
        }
    } else {
        uid = getuid()
    }
    if uid == 0 {
        if mode & 1 == 0 {
            return nil
        }
        if st.mode & 0o111 != 0 {
            return nil
        }
        return EACCES
    }
    let mutable fmode: uint32 = 0
    if uid as uint32 == st.uid {
        fmode = (st.mode >> 6) & 7
    } else {
        let mutable gid: integer = 0
        if flags & AT_EACCESS != 0 {
            gid = getegid()
        } else {
            gid = getgid()
        }
        if gid as uint32 == st.gid or is_group_member(st.gid as integer) {
            fmode = (st.mode >> 3) & 7
        } else {
            fmode = st.mode & 7
        }
    }
    if fmode & mode == mode {
        return nil
    }
    return EACCES
}

// FileHandle_inner is the argument to nameToHandleAt and openByHandleAt. We
// originally tried to generate it via unix/linux/types.go with "type
// fileHandle C.struct_file_handle" but that generated empty structs
// for mips64 and mips64le. Instead, hard code it for now (it's the
// same everywhere else) until the mips64 generator issue is fixed.
struct FileHandle_inner {
    export bytes: uint32,
    export type: int32,
}

// FileHandle represents the C struct file_handle used by
// name_to_handle_at (see NameToHandleAt) and open_by_handle_at (see
// OpenByHandleAt).
export struct FileHandle {
    export file_handle: &FileHandle_inner,
}

//x:linkname new_file_handle cmd/vendor/golang.org/x/sys/unix.NewFileHandle
// new_file_handle constructs a FileHandle.
export function new_file_handle(handle_type: int32, handle: [byte]) -> FileHandle {
    const HDR_SIZE = unsafe::sizeof(FileHandle_inner {})
    let mutable buf = ([byte])::with_length(HDR_SIZE + (handle.length() as uintptr))
    buf[HDR_SIZE..].copy_from(handle)
    let mutable fh = (&buf[0]) as unsafe::Pointer as &FileHandle_inner
    fh.type = handle_type
    fh.bytes = handle.length() as uint32
    return FileHandle { file_handle: fh }
}

export function (fh: &FileHandle).size() -> integer {
    return fh.file_handle.bytes as integer
}

export function (fh: &FileHandle).type() -> int32 {
    return fh.file_handle.type
}

export function (mutable fh: &FileHandle).bytes() -> [byte] {
    let n = fh.size()
    if n == 0 {
        return nil
    }
    return unsafe::slice((((&fh.file_handle.type) as unsafe::Pointer as uintptr) + 4) as unsafe::Pointer as &byte, n)
}

//x:linkname name_to_handle_at cmd/vendor/golang.org/x/sys/unix.NameToHandleAt
// name_to_handle_at wraps the name_to_handle_at system call; it obtains
// a handle for a path name.
export function name_to_handle_at(dirfd: integer, path: string, flags: integer) -> (FileHandle, integer, Error) {
    let handle = FileHandle {}
    let mount_id: integer = 0
    let mutable err: Error = nil
    let mutable mid: C_int = 0
    let mutable size = (32 + unsafe::sizeof(FileHandle_inner {})) as uint32
    let mutable did_resize = false
    loop {
        let mutable buf = ([byte])::with_length(size)
        let mutable fh = (&buf[0]) as unsafe::Pointer as &FileHandle_inner
        fh.bytes = size - (unsafe::sizeof(FileHandle_inner {}) as uint32)
        err = name_to_handle_at_inner(dirfd, path, fh, &mid, flags)
        if err == EOVERFLOW {
            if did_resize {
                return (handle, mount_id, err)
            }
            did_resize = true
            size = fh.bytes + (unsafe::sizeof(FileHandle_inner {}) as uint32)
            continue
        }
        if err != nil {
            return (handle, mount_id, err)
        }
        return (FileHandle { file_handle: fh }, mid as integer, nil)
    }
}

//x:linkname open_by_handle_at cmd/vendor/golang.org/x/sys/unix.OpenByHandleAt
// open_by_handle_at wraps the open_by_handle_at system call; it opens a
// file via a handle as previously returned by NameToHandleAt.
export function open_by_handle_at(mount_fd: integer, handle: FileHandle, flags: integer) -> (integer, Error) {
    return open_by_handle_at_inner(mount_fd, handle.file_handle, flags)
}

//x:linkname klogset cmd/vendor/golang.org/x/sys/unix.Klogset
// klogset wraps the sys_syslog system call; it sets console_loglevel to
// the value specified by arg and passes a dummy pointer to bufp.
export function klogset(typ: integer, arg: integer) -> Error {
    let p: unsafe::Pointer = nil
    let (_, _, errno) = syscall(SYS_SYSLOG, typ as uintptr, p as uintptr, arg as uintptr)
    if errno != 0 {
        return errno_err(errno)
    }
    return nil
}

// RemoteIovec is Iovec with the pointer replaced with an integer.
// It is used for ProcessVMReadv and ProcessVMWritev, where the pointer
// refers to a location in a different process' address space, which
// would confuse the Go garbage collector.
export struct RemoteIovec {
    export base: uintptr,
    export len: integer,
}

//x:linkname make_itimerval cmd/vendor/golang.org/x/sys/unix.MakeItimerval
// make_itimerval creates an Itimerval from interval and value durations.
export function make_itimerval(interval: time_pkg::Duration, value: time_pkg::Duration) -> Itimerval {
    return Itimerval { interval: nsec_to_timeval(interval.nanoseconds()), value: nsec_to_timeval(value.nanoseconds()) }
}

// A value which may be passed to the which parameter for Getitimer and
// Setitimer.
export type ItimerWhich = integer

export const ITIMER_REAL_inner: ItimerWhich = ITIMER_REAL

export const ITIMER_VIRTUAL_inner: ItimerWhich = ITIMER_VIRTUAL

export const ITIMER_PROF_inner: ItimerWhich = ITIMER_PROF

//x:linkname getitimer cmd/vendor/golang.org/x/sys/unix.Getitimer
// getitimer wraps getitimer(2) to return the current value of the timer
// specified by which.
export function getitimer(which: ItimerWhich) -> (Itimerval, Error) {
    let mutable it = Itimerval {}
    {
        let err = getitimer_inner(which as integer, &it)
        if err != nil {
            return (Itimerval {}, err)
        }
    }
    return (it, nil)
}

//x:linkname setitimer cmd/vendor/golang.org/x/sys/unix.Setitimer
// setitimer wraps setitimer(2) to arm or disarm the timer specified by which.
// It returns the previous value of the timer.
// If the Itimerval argument is the zero value, the timer will be disarmed.
export function setitimer(which: ItimerWhich, mutable it: Itimerval) -> (Itimerval, Error) {
    let mutable prev = Itimerval {}
    {
        let err = setitimer_inner(which as integer, &it, &prev)
        if err != nil {
            return (Itimerval {}, err)
        }
    }
    return (prev, nil)
}

//x:linkname pthread_sigmask cmd/vendor/golang.org/x/sys/unix.PthreadSigmask
export function pthread_sigmask(how: integer, set: &Sigset_t, mutable oldset: &Sigset_t) -> Error {
    if oldset != nil {
        *oldset = Sigset_t {}
    }
    return rt_sigprocmask(how, set, oldset, C_NSIG / 8)
}

//x:linkname getresuid cmd/vendor/golang.org/x/sys/unix.Getresuid
export function getresuid() -> (integer, integer, integer) {
    let mutable r: C_int = 0
    let mutable e: C_int = 0
    let mutable s: C_int = 0
    getresuid_inner(&r, &e, &s)
    return (r as integer, e as integer, s as integer)
}

//x:linkname getresgid cmd/vendor/golang.org/x/sys/unix.Getresgid
export function getresgid() -> (integer, integer, integer) {
    let mutable r: C_int = 0
    let mutable e: C_int = 0
    let mutable s: C_int = 0
    getresgid_inner(&r, &e, &s)
    return (r as integer, e as integer, s as integer)
}

//x:linkname pselect cmd/vendor/golang.org/x/sys/unix.Pselect
// pselect is a wrapper around the Linux pselect6 system call.
// This version does not modify the timeout argument.
export function pselect(nfd: integer, r: &FdSet, w: &FdSet, e: &FdSet, timeout: &Timespec, sigmask: &Sigset_t) -> (integer, Error) {
    let mutable mutable_timeout: &Timespec = nil
    if timeout != nil {
        mutable_timeout = &Timespec {}
        *mutable_timeout = *timeout
    }
    let mutable kernel_mask: &Sigset_argpack = nil
    if sigmask != nil {
        let word_bits = 32 << (~(0 as uintptr) >> 63)
        let sigset_words = (C_NSIG - 1 + word_bits - 1) / word_bits
        let sigset_bytes = (sigset_words * (word_bits / 8)) as uintptr
        kernel_mask = &Sigset_argpack { ss: sigmask, ss_len: sigset_bytes }
    }
    return pselect6(nfd, r, w, e, mutable_timeout, kernel_mask)
}

//x:linkname sched_set_attr cmd/vendor/golang.org/x/sys/unix.SchedSetAttr
// sched_set_attr is a wrapper for sched_setattr(2) syscall.
// https://man7.org/linux/man-pages/man2/sched_setattr.2.html
export function sched_set_attr(pid: integer, mutable attr: &SchedAttr, flags: uint) -> Error {
    if attr == nil {
        return EINVAL
    }
    attr.size = SIZEOF_SCHED_ATTR
    return sched_setattr(pid, attr, flags)
}

//x:linkname sched_get_attr cmd/vendor/golang.org/x/sys/unix.SchedGetAttr
// sched_get_attr is a wrapper for sched_getattr(2) syscall.
// https://man7.org/linux/man-pages/man2/sched_getattr.2.html
export function sched_get_attr(pid: integer, flags: uint) -> (&SchedAttr, Error) {
    let attr = &SchedAttr {}
    {
        let err = sched_getattr(pid, attr, SIZEOF_SCHED_ATTR, flags)
        if err != nil {
            return (nil, err)
        }
    }
    return (attr, nil)
}

//x:linkname set_mem_policy cmd/vendor/golang.org/x/sys/unix.SetMemPolicy
export function set_mem_policy(mode: integer, mask: &CPUSet) -> Error {
    return set_mem_policy_inner(mode, mask as unsafe::Pointer, CPU_SETSIZE)
}

//x:linkname set_mem_policy_dynamic cmd/vendor/golang.org/x/sys/unix.SetMemPolicyDynamic
export function set_mem_policy_dynamic(mode: integer, mask: CPUSetDynamic) -> Error {
    return set_mem_policy_inner(mode, mask.pointer(), mask.size())
}
