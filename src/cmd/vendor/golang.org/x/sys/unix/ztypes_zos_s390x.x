// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build zos && s390x
// Hand edited based on ztypes_linux_s390x.go
// TODO: auto-generate.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/ztypes_zos_s390x.go
module unix

export const SIZEOF_PTR = 0x8

export const SIZEOF_SHORT = 0x2

export const SIZEOF_INT = 0x4

export const SIZEOF_LONG = 0x8

export const SIZEOF_LONG_LONG = 0x8

export const PATH_MAX = 0x1000

export const SIZEOF_SOCKADDR_ANY = 128

export const SIZEOF_CMSGHDR = 12

export const SIZEOF_IP_MREQ = 8

export const SIZEOF_I_PV6_MREQ = 20

export const SIZEOF_ICM_PV6_FILTER = 32

export const SIZEOF_I_PV6_MTU_INFO = 32

export const SIZEOF_INET4_PKTINFO = 8

export const SIZEOF_INET6_PKTINFO = 20

export const SIZEOF_LINGER = 8

export const SIZEOF_SOCKADDR_INET4 = 16

export const SIZEOF_SOCKADDR_INET6 = 28

export const SIZEOF_TCP_INFO = 0x68

export const SIZEOF_UCRED = 12

type C_short = int16

type C_int = int32

type C_long = int64

type C_long_long = int64

export struct Timespec {
    export sec: int64,
    export nsec: int64,
}

export struct Timeval {
    export sec: int64,
    export usec: int64,
}

struct Timeval_zos {
    export sec: int64,
    _pad0: [byte; 4],
    export usec: int32,
}

export struct Tms {
    export utime: uint32,
    export stime: uint32,
    export cutime: uint32,
    export cstime: uint32,
}

export type Time_t = int64

export struct Utimbuf {
    export actime: int64,
    export modtime: int64,
}

export struct Utsname {
    export sysname: [byte; 16],
    export nodename: [byte; 32],
    export release: [byte; 8],
    export version: [byte; 8],
    export machine: [byte; 16],
}

export struct Ucred {
    export pid: int32,
    export uid: uint32,
    export gid: uint32,
}

export struct RawSockaddrInet4 {
    export len: uint8,
    export family: uint8,
    export port: uint16,
    export addr: [byte; 4],
    export zero: [uint8; 8],
}

export struct RawSockaddrInet6 {
    export len: uint8,
    export family: uint8,
    export port: uint16,
    export flowinfo: uint32,
    export addr: [byte; 16],
    export scope_id: uint32,
}

export struct RawSockaddrUnix {
    export len: uint8,
    export family: uint8,
    export path: [int8; 108],
}

export struct RawSockaddr {
    export len: uint8,
    export family: uint8,
    export data: [uint8; 14],
}

export struct RawSockaddrAny {
    export addr: RawSockaddr,
    _pad0: [uint8; 112],
}

type Socklen = uint32

export struct Linger {
    export onoff: int32,
    export linger: int32,
}

export struct Iovec {
    export base: &byte,
    export len: uint64,
}

export struct IPMreq {
    export multiaddr: [byte; 4],
    export interface: [byte; 4],
}

export struct IPv6Mreq {
    export multiaddr: [byte; 16],
    export interface: uint32,
}

export struct Msghdr {
    export name: &byte,
    export iov: &Iovec,
    export control: &byte,
    export flags: int32,
    export namelen: int32,
    export iovlen: int32,
    export controllen: int32,
}

export struct Cmsghdr {
    export len: int32,
    export level: int32,
    export type: int32,
}

export struct Inet4Pktinfo {
    export addr: [byte; 4],
    export ifindex: uint32,
}

export struct Inet6Pktinfo {
    export addr: [byte; 16],
    export ifindex: uint32,
}

export struct IPv6MTUInfo {
    export addr: RawSockaddrInet6,
    export mtu: uint32,
}

export struct ICMPv6Filter {
    export data: [uint32; 8],
}

export struct TCPInfo {
    export state: uint8,
    export ca_state: uint8,
    export retransmits: uint8,
    export probes: uint8,
    export backoff: uint8,
    export options: uint8,
    export rto: uint32,
    export ato: uint32,
    export snd_mss: uint32,
    export rcv_mss: uint32,
    export unacked: uint32,
    export sacked: uint32,
    export lost: uint32,
    export retrans: uint32,
    export fackets: uint32,
    export last_data_sent: uint32,
    export last_ack_sent: uint32,
    export last_data_recv: uint32,
    export last_ack_recv: uint32,
    export pmtu: uint32,
    export rcv_ssthresh: uint32,
    export rtt: uint32,
    export rttvar: uint32,
    export snd_ssthresh: uint32,
    export snd_cwnd: uint32,
    export advmss: uint32,
    export reordering: uint32,
    export rcv_rtt: uint32,
    export rcv_space: uint32,
    export total_retrans: uint32,
}

type Gid_t = uint32

struct Rusage_zos {
    export utime: Timeval_zos,
    export stime: Timeval_zos,
}

export struct Rusage {
    export utime: Timeval,
    export stime: Timeval,
    export maxrss: int64,
    export ixrss: int64,
    export idrss: int64,
    export isrss: int64,
    export minflt: int64,
    export majflt: int64,
    export nswap: int64,
    export inblock: int64,
    export oublock: int64,
    export msgsnd: int64,
    export msgrcv: int64,
    export nsignals: int64,
    export nvcsw: int64,
    export nivcsw: int64,
}

export struct Rlimit {
    export cur: uint64,
    export max: uint64,
}

// { int, short, short } in poll.h
export struct PollFd {
    export fd: int32,
    export events: int16,
    export revents: int16,
}

export struct Stat_t {
    export dev: uint64,
    export ino: uint64,
    export nlink: uint64,
    export mode: uint32,
    export uid: uint32,
    export gid: uint32,
    _int32: int32,
    export rdev: uint64,
    export size: int64,
    export atim: Timespec,
    export mtim: Timespec,
    export ctim: Timespec,
    export blksize: int64,
    export blocks: int64,
    _pad1: [int64; 3],
}

export struct Stat_LE_t {
    _pad0: [byte; 4],
    export length: uint16,
    export version: uint16,
    export mode: int32,
    export ino: uint32,
    export dev: uint32,
    export nlink: int32,
    export uid: int32,
    export gid: int32,
    export size: int64,
    export atim31: [byte; 4],
    export mtim31: [byte; 4],
    export ctim31: [byte; 4],
    export rdev: uint32,
    export auditoraudit: uint32,
    export useraudit: uint32,
    export blksize: int32,
    export creatim31: [byte; 4],
    export audit_id: [byte; 16],
    _pad1: [byte; 4],
    export file_tag: struct { export ccsid: uint16, export txtflag: uint16 },
    export charset_id: [byte; 8],
    export blocks: int64,
    export genvalue: uint32,
    export reftim31: [byte; 4],
    export fid: [byte; 8],
    export filefmt: byte,
    export fspflag2: byte,
    _pad2: [byte; 2],
    export ctimemsec: int32,
    export seclabel: [byte; 8],
    _pad3: [byte; 4],
    _pad4: [byte; 4],
    export atim: Time_t,
    export mtim: Time_t,
    export ctim: Time_t,
    export creatim: Time_t,
    export reftim: Time_t,
    _pad5: [byte; 24],
}

export struct Statvfs_t {
    export id: [byte; 4],
    export len: int32,
    export bsize: uint64,
    export blocks: uint64,
    export usedspace: uint64,
    export bavail: uint64,
    export flag: uint64,
    export maxfilesize: int64,
    _pad0: [byte; 16],
    export frsize: uint64,
    export bfree: uint64,
    export files: uint32,
    export ffree: uint32,
    export favail: uint32,
    export namemax31: uint32,
    export invarsec: uint32,
    _pad1: [byte; 4],
    export fsid: uint64,
    export namemax: uint64,
}

export struct Statfs_t {
    export type: uint64,
    export bsize: uint64,
    export blocks: uint64,
    export bfree: uint64,
    export bavail: uint64,
    export files: uint32,
    export ffree: uint32,
    export fsid: uint64,
    export namelen: uint64,
    export frsize: uint64,
    export flags: uint64,
    _pad0: [uint64; 4],
}

struct DirentLE {
    export reclen: uint16,
    export namlen: uint16,
    export ino: uint32,
    export extra: uintptr,
    export name: [byte; 256],
}

export struct Dirent {
    export ino: uint64,
    export off: int64,
    export reclen: uint16,
    export type: uint8,
    export name: [uint8; 256],
    _pad0: [byte; 5],
}

export struct FdSet {
    export bits: [int32; 64],
}

// This struct is packed on z/OS so it can't be used directly.
export struct Flock_t {
    export type: int16,
    export whence: int16,
    export start: int64,
    export len: int64,
    export pid: int32,
}

export struct F_cnvrt {
    export cvtcmd: int32,
    export pccsid: int16,
    export fccsid: int16,
}

export struct Termios {
    export cflag: uint32,
    export iflag: uint32,
    export lflag: uint32,
    export oflag: uint32,
    export cc: [uint8; 11],
}

export struct Winsize {
    export row: uint16,
    export col: uint16,
    export xpixel: uint16,
    export ypixel: uint16,
}

export struct W_Mnth {
    export hid: [byte; 4],
    export size: int32,
    export cur1: int32,
    export cur2: int32,
    export devno: uint32,
    _pad0: [byte; 4],
}

export struct W_Mntent {
    export fstype: uint32,
    export mode: uint32,
    export dev: uint32,
    export parentdev: uint32,
    export rootino: uint32,
    export status: byte,
    export ddname: [byte; 9],
    export fstname: [byte; 9],
    export fsname: [byte; 45],
    export pathlen: uint32,
    export mountpoint: [byte; 1024],
    export jobname: [byte; 8],
    export pid: int32,
    export parmoffset: int32,
    export parmlen: int16,
    export owner: [byte; 8],
    export quiesceowner: [byte; 8],
    _pad0: [byte; 38],
}

export struct EpollEvent {
    export events: uint32,
    _int32: int32,
    export fd: int32,
    export pad: int32,
}

export struct InotifyEvent {
    export wd: int32,
    export mask: uint32,
    export cookie: uint32,
    export len: uint32,
    export name: string,
}

export const SIZEOF_INOTIFY_EVENT = 0x10

export struct ConsMsg2 {
    export cm2_format: uint16,
    export cm2_r1: uint16,
    export cm2_msglength: uint32,
    export cm2_msg: &byte,
    export cm2_r2: [byte; 4],
    export cm2_r3: [byte; 4],
    export cm2_routcde: &uint32,
    export cm2_descr: &uint32,
    export cm2_msgflag: uint32,
    export cm2_token: uint32,
    export cm2_msgid: &uint32,
    export cm2_r4: [byte; 4],
    export cm2_dom_token: uint32,
    export cm2_dom_msgid: &uint32,
    export cm2_mod_cartptr: &byte,
    export cm2_mod_considptr: &byte,
    export cm2_msg_cart: [byte; 8],
    export cm2_msg_consid: [byte; 4],
    export cm2_r5: [byte; 12],
}

export const CC_MODIFY = 1

export const CC_STOP = 2

export const CONSOLE_FORMAT_2 = 2

export const CONSOLE_FORMAT_3 = 3

export const CONSOLE_HRDCPY = 0x80000000

export struct OpenHow {
    export flags: uint64,
    export mode: uint64,
    export resolve: uint64,
}

export const SIZEOF_OPEN_HOW = 0x18

export const RESOLVE_CACHED = 0x20

export const RESOLVE_BENEATH = 0x8

export const RESOLVE_IN_ROOT = 0x10

export const RESOLVE_NO_MAGICLINKS = 0x2

export const RESOLVE_NO_SYMLINKS = 0x4

export const RESOLVE_NO_XDEV = 0x1

export struct Siginfo {
    export signo: int32,
    export errno: int32,
    export code: int32,
    export pid: int32,
    export uid: uint32,
    _pad0: [byte; 44],
}

export struct SysvIpcPerm {
    export uid: uint32,
    export gid: uint32,
    export cuid: uint32,
    export cgid: uint32,
    export mode: int32,
}

export struct SysvShmDesc {
    export perm: SysvIpcPerm,
    _pad0: [byte; 4],
    export lpid: int32,
    export cpid: int32,
    export nattch: uint32,
    _pad1: [byte; 4],
    _pad2: [byte; 4],
    _pad3: [byte; 4],
    _int32_4: int32,
    _uint8_5: uint8,
    _uint8_6: uint8,
    _uint16_7: uint16,
    _pad8: &byte,
    export segsz: uint64,
    export atime: Time_t,
    export dtime: Time_t,
    export ctime: Time_t,
}

export struct SysvShmDesc64 {
    export perm: SysvIpcPerm,
    _pad0: [byte; 4],
    export lpid: int32,
    export cpid: int32,
    export nattch: uint32,
    _pad1: [byte; 4],
    _pad2: [byte; 4],
    _pad3: [byte; 4],
    _int32_4: int32,
    _byte_5: byte,
    _uint8_6: uint8,
    _uint16_7: uint16,
    _pad8: &byte,
    export segsz: uint64,
    export atime: int64,
    export dtime: int64,
    export ctime: int64,
}
