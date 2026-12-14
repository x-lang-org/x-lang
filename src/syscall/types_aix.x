// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo -godefs.  See also mkerrors.sh and mkall.sh
// 
// +godefs map struct_in_addr [4]byte /* in_addr */
// +godefs map struct_in6_addr [16]byte /* in6_addr */

// Translated from go1.27.5 src/syscall/types_aix.go
module syscall

import "C" as c

const SIZEOF_PTR = c::sizeof_ptr

const SIZEOF_SHORT = c::sizeof_short

const SIZEOF_INT = c::sizeof_int

const SIZEOF_LONG = c::sizeof_long

const SIZEOF_LONG_LONG = c::sizeof_longlong

export const PATH_MAX = c::path_max

type C_short = c::Short

type C_int = c::Int

type C_long = c::Long

type C_long_long = c::Longlong

export type Timespec = c::Struct_timespec

export type Timeval = c::Struct_timeval

export type Timeval32 = c::Struct_timeval32

export type Timezone = c::Struct_timezone

export type Rusage = c::Struct_rusage

export type Rlimit = c::Struct_rlimit

type Pid_t = c::Pid_t

type Gid_t = c::Gid_t

export type Flock_t = c::Struct_flock

export type Stat_t = c::Struct_stat

export type Statfs_t = c::Struct_statfs

export type Fsid64_t = c::Fsid64_t

export type StTimespec_t = c::St_timespec_t

export type Dirent = c::Struct_dirent

export type RawSockaddrInet4 = c::Struct_sockaddr_in

export type RawSockaddrInet6 = c::Struct_sockaddr_in6

export type RawSockaddrUnix = c::Struct_sockaddr_un

export type RawSockaddrDatalink = c::Struct_sockaddr_dl

export type RawSockaddr = c::Struct_sockaddr

export type RawSockaddrAny = c::Struct_sockaddr_any

type Socklen = c::Socklen_t

export type Cmsghdr = c::Struct_cmsghdr

export type ICMPv6Filter = c::Struct_icmp6_filter

export type Iovec = c::Struct_iovec

export type IPMreq = c::Struct_ip_mreq

export type IPv6Mreq = c::Struct_ipv6_mreq

export type Linger = c::Struct_linger

export type Msghdr = c::Struct_msghdr

export const SIZEOF_SOCKADDR_INET4 = c::sizeof_struct_sockaddr_in

export const SIZEOF_SOCKADDR_INET6 = c::sizeof_struct_sockaddr_in6

export const SIZEOF_SOCKADDR_ANY = c::sizeof_struct_sockaddr_any

export const SIZEOF_SOCKADDR_UNIX = c::sizeof_struct_sockaddr_un

export const SIZEOF_SOCKADDR_DATALINK = c::sizeof_struct_sockaddr_dl

export const SIZEOF_LINGER = c::sizeof_struct_linger

export const SIZEOF_IP_MREQ = c::sizeof_struct_ip_mreq

export const SIZEOF_I_PV6_MREQ = c::sizeof_struct_ipv6_mreq

export const SIZEOF_MSGHDR = c::sizeof_struct_msghdr

export const SIZEOF_CMSGHDR = c::sizeof_struct_cmsghdr

export const SIZEOF_ICM_PV6_FILTER = c::sizeof_struct_icmp6_filter

export const PTRACE_TRACEME = c::pt_trace_me

export const PTRACE_CONT = c::pt_continue

export const PTRACE_KILL = c::pt_kill

export const SIZEOF_IF_MSGHDR = c::sizeof_struct_if_msghdr

export type IfMsgHdr = c::Struct_if_msghdr

export type Utsname = c::Struct_utsname

const AT_FDCWD = c::at_fdcwd

const AT_REMOVEDIR = c::at_removedir

const AT_SYMLINK_NOFOLLOW = c::at_symlink_nofollow

export type Termios = c::Struct_termios
