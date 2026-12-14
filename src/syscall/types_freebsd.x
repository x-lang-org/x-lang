// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo -godefs.  See also mkerrors.sh and mkall.sh
// 
// +godefs map struct_in_addr [4]byte /* in_addr */
// +godefs map struct_in6_addr [16]byte /* in6_addr */

// Translated from go1.27.5 src/syscall/types_freebsd.go
module syscall

import "C" as c

const SIZEOF_PTR = c::sizeof_ptr

const SIZEOF_SHORT = c::sizeof_short

const SIZEOF_INT = c::sizeof_int

const SIZEOF_LONG = c::sizeof_long

const SIZEOF_LONG_LONG = c::sizeof_longlong

type C_short = c::Short

type C_int = c::Int

type C_long = c::Long

type C_long_long = c::Longlong

export type Timespec = c::Struct_timespec

export type Timeval = c::Struct_timeval

export type Rusage = c::Struct_rusage

export type Rlimit = c::Struct_rlimit

type Gid_t = c::Gid_t

export const S_IFMT = c::s_ifmt

export const S_IFIFO = c::s_ififo

export const S_IFCHR = c::s_ifchr

export const S_IFDIR = c::s_ifdir

export const S_IFBLK = c::s_ifblk

export const S_IFREG = c::s_ifreg

export const S_IFLNK = c::s_iflnk

export const S_IFSOCK = c::s_ifsock

export const S_ISUID = c::s_isuid

export const S_ISGID = c::s_isgid

export const S_ISVTX = c::s_isvtx

export const S_IRUSR = c::s_irusr

export const S_IWUSR = c::s_iwusr

export const S_IXUSR = c::s_ixusr

export const S_IRWXG = c::s_irwxg

export const S_IRWXO = c::s_irwxo

const STATFS_VERSION = c::statfs_version

const DIRBLKSIZ = c::dirblksiz

export type Stat_t = c::Struct_stat

export type Statfs_t = c::Struct_statfs

export type Flock_t = c::Struct_flock

export type Dirent = c::Struct_dirent

export type Fsid = c::Struct_fsid

const PATH_MAX = c::path_max

export type RawSockaddrInet4 = c::Struct_sockaddr_in

export type RawSockaddrInet6 = c::Struct_sockaddr_in6

export type RawSockaddrUnix = c::Struct_sockaddr_un

export type RawSockaddrDatalink = c::Struct_sockaddr_dl

export type RawSockaddr = c::Struct_sockaddr

export type RawSockaddrAny = c::Struct_sockaddr_any

type Socklen = c::Socklen_t

export type Linger = c::Struct_linger

export type Iovec = c::Struct_iovec

export type IPMreq = c::Struct_ip_mreq

export type IPMreqn = c::Struct_ip_mreqn

export type IPv6Mreq = c::Struct_ipv6_mreq

export type Msghdr = c::Struct_msghdr

export type Cmsghdr = c::Struct_cmsghdr

export type Inet6Pktinfo = c::Struct_in6_pktinfo

export type IPv6MTUInfo = c::Struct_ip6_mtuinfo

export type ICMPv6Filter = c::Struct_icmp6_filter

export const SIZEOF_SOCKADDR_INET4 = c::sizeof_struct_sockaddr_in

export const SIZEOF_SOCKADDR_INET6 = c::sizeof_struct_sockaddr_in6

export const SIZEOF_SOCKADDR_ANY = c::sizeof_struct_sockaddr_any

export const SIZEOF_SOCKADDR_UNIX = c::sizeof_struct_sockaddr_un

export const SIZEOF_SOCKADDR_DATALINK = c::sizeof_struct_sockaddr_dl

export const SIZEOF_LINGER = c::sizeof_struct_linger

export const SIZEOF_IP_MREQ = c::sizeof_struct_ip_mreq

export const SIZEOF_IP_MREQN = c::sizeof_struct_ip_mreqn

export const SIZEOF_I_PV6_MREQ = c::sizeof_struct_ipv6_mreq

export const SIZEOF_MSGHDR = c::sizeof_struct_msghdr

export const SIZEOF_CMSGHDR = c::sizeof_struct_cmsghdr

export const SIZEOF_INET6_PKTINFO = c::sizeof_struct_in6_pktinfo

export const SIZEOF_I_PV6_MTU_INFO = c::sizeof_struct_ip6_mtuinfo

export const SIZEOF_ICM_PV6_FILTER = c::sizeof_struct_icmp6_filter

export const PTRACE_TRACEME = c::pt_trace_me

export const PTRACE_CONT = c::pt_continue

export const PTRACE_KILL = c::pt_kill

export type Kevent_t = c::Struct_kevent_freebsd11

export type FdSet = c::Fd_set

const SIZEOF_IF_MSGHDR_inner = c::sizeof_struct_if_msghdr

export const SIZEOF_IF_MSGHDR = c::sizeof_struct_if_msghdr8

const SIZEOF_IF_DATA_inner = c::sizeof_struct_if_data

export const SIZEOF_IF_DATA = c::sizeof_struct_if_data8

export const SIZEOF_IFA_MSGHDR = c::sizeof_struct_ifa_msghdr

export const SIZEOF_IFMA_MSGHDR = c::sizeof_struct_ifma_msghdr

export const SIZEOF_IF_ANNOUNCE_MSGHDR = c::sizeof_struct_if_announcemsghdr

export const SIZEOF_RT_MSGHDR = c::sizeof_struct_rt_msghdr

export const SIZEOF_RT_METRICS = c::sizeof_struct_rt_metrics

type IfMsghdr_inner = c::Struct_if_msghdr

export type IfMsghdr = c::Struct_if_msghdr8

type IfData_inner = c::Struct_if_data

export type IfData = c::Struct_if_data8

export type IfaMsghdr = c::Struct_ifa_msghdr

export type IfmaMsghdr = c::Struct_ifma_msghdr

export type IfAnnounceMsghdr = c::Struct_if_announcemsghdr

export type RtMsghdr = c::Struct_rt_msghdr

export type RtMetrics = c::Struct_rt_metrics

export const SIZEOF_BPF_VERSION = c::sizeof_struct_bpf_version

export const SIZEOF_BPF_STAT = c::sizeof_struct_bpf_stat

export const SIZEOF_BPF_ZBUF = c::sizeof_struct_bpf_zbuf

export const SIZEOF_BPF_PROGRAM = c::sizeof_struct_bpf_program

export const SIZEOF_BPF_INSN = c::sizeof_struct_bpf_insn

export const SIZEOF_BPF_HDR = c::sizeof_struct_bpf_hdr

export const SIZEOF_BPF_ZBUF_HEADER = c::sizeof_struct_bpf_zbuf_header

export type BpfVersion = c::Struct_bpf_version

export type BpfStat = c::Struct_bpf_stat

export type BpfZbuf = c::Struct_bpf_zbuf

export type BpfProgram = c::Struct_bpf_program

export type BpfInsn = c::Struct_bpf_insn

export type BpfHdr = c::Struct_bpf_hdr

export type BpfZbufHeader = c::Struct_bpf_zbuf_header

const AT_FDCWD = c::at_fdcwd

const AT_SYMLINK_FOLLOW = c::at_symlink_follow

const AT_SYMLINK_NOFOLLOW = c::at_symlink_nofollow

export type Termios = c::Struct_termios
