// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo -godefs.  See also mkerrors.sh and mkall.sh
// 
// +godefs map struct_in_addr [4]byte /* in_addr */
// +godefs map struct_in6_addr [16]byte /* in6_addr */

// Translated from go1.27.5 src/syscall/types_linux.go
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

export type Timex = c::Struct_timex

export type Time_t = c::Time_t

export type Tms = c::Struct_tms

export type Utimbuf = c::Struct_utimbuf

export type Rusage = c::Struct_rusage

export type Rlimit = c::Struct_rlimit

type Gid_t = c::Gid_t

export type Stat_t = c::Struct_stat

type StatxTimestamp = c::Struct_statx_timestamp

type Statx_t = c::Struct_statx

export type Statfs_t = c::Struct_statfs

export type Dirent = c::Struct_dirent

export type Fsid = c::Fsid_t

export type Flock_t = c::Struct_flock

export type RawSockaddrInet4 = c::Struct_sockaddr_in

export type RawSockaddrInet6 = c::Struct_sockaddr_in6

export type RawSockaddrUnix = c::Struct_my_sockaddr_un

export type RawSockaddrLinklayer = c::Struct_sockaddr_ll

export type RawSockaddrNetlink = c::Struct_sockaddr_nl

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

export type Inet4Pktinfo = c::Struct_in_pktinfo

export type Inet6Pktinfo = c::Struct_in6_pktinfo

export type IPv6MTUInfo = c::Struct_ip6_mtuinfo

export type ICMPv6Filter = c::Struct_icmp6_filter

export type Ucred = c::Struct_ucred

export type TCPInfo = c::Struct_tcp_info

export const SIZEOF_SOCKADDR_INET4 = c::sizeof_struct_sockaddr_in

export const SIZEOF_SOCKADDR_INET6 = c::sizeof_struct_sockaddr_in6

export const SIZEOF_SOCKADDR_ANY = c::sizeof_struct_sockaddr_any

export const SIZEOF_SOCKADDR_UNIX = c::sizeof_struct_sockaddr_un

export const SIZEOF_SOCKADDR_LINKLAYER = c::sizeof_struct_sockaddr_ll

export const SIZEOF_SOCKADDR_NETLINK = c::sizeof_struct_sockaddr_nl

export const SIZEOF_LINGER = c::sizeof_struct_linger

export const SIZEOF_IP_MREQ = c::sizeof_struct_ip_mreq

export const SIZEOF_IP_MREQN = c::sizeof_struct_ip_mreqn

export const SIZEOF_I_PV6_MREQ = c::sizeof_struct_ipv6_mreq

export const SIZEOF_MSGHDR = c::sizeof_struct_msghdr

export const SIZEOF_CMSGHDR = c::sizeof_struct_cmsghdr

export const SIZEOF_INET4_PKTINFO = c::sizeof_struct_in_pktinfo

export const SIZEOF_INET6_PKTINFO = c::sizeof_struct_in6_pktinfo

export const SIZEOF_I_PV6_MTU_INFO = c::sizeof_struct_ip6_mtuinfo

export const SIZEOF_ICM_PV6_FILTER = c::sizeof_struct_icmp6_filter

export const SIZEOF_UCRED = c::sizeof_struct_ucred

export const SIZEOF_TCP_INFO = c::sizeof_struct_tcp_info

export const IFA_UNSPEC = c::ifa_unspec

export const IFA_ADDRESS = c::ifa_address

export const IFA_LOCAL = c::ifa_local

export const IFA_LABEL = c::ifa_label

export const IFA_BROADCAST = c::ifa_broadcast

export const IFA_ANYCAST = c::ifa_anycast

export const IFA_CACHEINFO = c::ifa_cacheinfo

export const IFA_MULTICAST = c::ifa_multicast

export const IFLA_UNSPEC = c::ifla_unspec

export const IFLA_ADDRESS = c::ifla_address

export const IFLA_BROADCAST = c::ifla_broadcast

export const IFLA_IFNAME = c::ifla_ifname

export const IFLA_MTU = c::ifla_mtu

export const IFLA_LINK = c::ifla_link

export const IFLA_QDISC = c::ifla_qdisc

export const IFLA_STATS = c::ifla_stats

export const IFLA_COST = c::ifla_cost

export const IFLA_PRIORITY = c::ifla_priority

export const IFLA_MASTER = c::ifla_master

export const IFLA_WIRELESS = c::ifla_wireless

export const IFLA_PROTINFO = c::ifla_protinfo

export const IFLA_TXQLEN = c::ifla_txqlen

export const IFLA_MAP = c::ifla_map

export const IFLA_WEIGHT = c::ifla_weight

export const IFLA_OPERSTATE = c::ifla_operstate

export const IFLA_LINKMODE = c::ifla_linkmode

export const IFLA_LINKINFO = c::ifla_linkinfo

export const IFLA_NET_NS_PID = c::ifla_net_ns_pid

export const IFLA_IFALIAS = c::ifla_ifalias

export const IFLA_MAX = c::ifla_max

export const RT_SCOPE_UNIVERSE = c::rt_scope_universe

export const RT_SCOPE_SITE = c::rt_scope_site

export const RT_SCOPE_LINK = c::rt_scope_link

export const RT_SCOPE_HOST = c::rt_scope_host

export const RT_SCOPE_NOWHERE = c::rt_scope_nowhere

export const RT_TABLE_UNSPEC = c::rt_table_unspec

export const RT_TABLE_COMPAT = c::rt_table_compat

export const RT_TABLE_DEFAULT = c::rt_table_default

export const RT_TABLE_MAIN = c::rt_table_main

export const RT_TABLE_LOCAL = c::rt_table_local

export const RT_TABLE_MAX = c::rt_table_max

export const RTA_UNSPEC = c::rta_unspec

export const RTA_DST = c::rta_dst

export const RTA_SRC = c::rta_src

export const RTA_IIF = c::rta_iif

export const RTA_OIF = c::rta_oif

export const RTA_GATEWAY = c::rta_gateway

export const RTA_PRIORITY = c::rta_priority

export const RTA_PREFSRC = c::rta_prefsrc

export const RTA_METRICS = c::rta_metrics

export const RTA_MULTIPATH = c::rta_multipath

export const RTA_FLOW = c::rta_flow

export const RTA_CACHEINFO = c::rta_cacheinfo

export const RTA_TABLE = c::rta_table

export const RTN_UNSPEC = c::rtn_unspec

export const RTN_UNICAST = c::rtn_unicast

export const RTN_LOCAL = c::rtn_local

export const RTN_BROADCAST = c::rtn_broadcast

export const RTN_ANYCAST = c::rtn_anycast

export const RTN_MULTICAST = c::rtn_multicast

export const RTN_BLACKHOLE = c::rtn_blackhole

export const RTN_UNREACHABLE = c::rtn_unreachable

export const RTN_PROHIBIT = c::rtn_prohibit

export const RTN_THROW = c::rtn_throw

export const RTN_NAT = c::rtn_nat

export const RTN_XRESOLVE = c::rtn_xresolve

export const RTNLGRP_NONE = c::rtnlgrp_none

export const RTNLGRP_LINK = c::rtnlgrp_link

export const RTNLGRP_NOTIFY = c::rtnlgrp_notify

export const RTNLGRP_NEIGH = c::rtnlgrp_neigh

export const RTNLGRP_TC = c::rtnlgrp_tc

export const RTNLGRP_IPV4_IFADDR = c::rtnlgrp_ipv4_ifaddr

export const RTNLGRP_IPV4_MROUTE = c::rtnlgrp_ipv4_mroute

export const RTNLGRP_IPV4_ROUTE = c::rtnlgrp_ipv4_route

export const RTNLGRP_IPV4_RULE = c::rtnlgrp_ipv4_rule

export const RTNLGRP_IPV6_IFADDR = c::rtnlgrp_ipv6_ifaddr

export const RTNLGRP_IPV6_MROUTE = c::rtnlgrp_ipv6_mroute

export const RTNLGRP_IPV6_ROUTE = c::rtnlgrp_ipv6_route

export const RTNLGRP_IPV6_IFINFO = c::rtnlgrp_ipv6_ifinfo

export const RTNLGRP_IPV6_PREFIX = c::rtnlgrp_ipv6_prefix

export const RTNLGRP_IPV6_RULE = c::rtnlgrp_ipv6_rule

export const RTNLGRP_ND_USEROPT = c::rtnlgrp_nd_useropt

export const SIZEOF_NL_MSGHDR = c::sizeof_struct_nlmsghdr

export const SIZEOF_NL_MSGERR = c::sizeof_struct_nlmsgerr

export const SIZEOF_RT_GENMSG = c::sizeof_struct_rtgenmsg

export const SIZEOF_NL_ATTR = c::sizeof_struct_nlattr

export const SIZEOF_RT_ATTR = c::sizeof_struct_rtattr

export const SIZEOF_IF_INFOMSG = c::sizeof_struct_ifinfomsg

export const SIZEOF_IF_ADDRMSG = c::sizeof_struct_ifaddrmsg

export const SIZEOF_RT_MSG = c::sizeof_struct_rtmsg

export const SIZEOF_RT_NEXTHOP = c::sizeof_struct_rtnexthop

export type NlMsghdr = c::Struct_nlmsghdr

export type NlMsgerr = c::Struct_nlmsgerr

export type RtGenmsg = c::Struct_rtgenmsg

export type NlAttr = c::Struct_nlattr

export type RtAttr = c::Struct_rtattr

export type IfInfomsg = c::Struct_ifinfomsg

export type IfAddrmsg = c::Struct_ifaddrmsg

export type RtMsg = c::Struct_rtmsg

export type RtNexthop = c::Struct_rtnexthop

export const SIZEOF_SOCK_FILTER = c::sizeof_struct_sock_filter

export const SIZEOF_SOCK_FPROG = c::sizeof_struct_sock_fprog

export type SockFilter = c::Struct_sock_filter

export type SockFprog = c::Struct_sock_fprog

export type InotifyEvent = c::Struct_inotify_event

export const SIZEOF_INOTIFY_EVENT = c::sizeof_struct_inotify_event

// Register structures
export type PtraceRegs = c::PtraceRegs

// Structures contained in PtraceRegs on s390x (exported by post.go)
type PtracePsw = c::PtracePsw

type PtraceFpregs = c::PtraceFpregs

type PtracePer = c::PtracePer

export type FdSet = c::Fd_set

export type Sysinfo_t = c::Struct_sysinfo

export type Utsname = c::Struct_utsname

export type Ustat_t = c::Struct_ustat

export type EpollEvent = c::Struct_my_epoll_event

const AT_FDCWD = c::at_fdcwd

const AT_REMOVEDIR = c::at_removedir

const AT_SYMLINK_NOFOLLOW = c::at_symlink_nofollow

const AT_EACCESS = c::at_eaccess

const AT_EMPTY_PATH = c::at_empty_path

const AT_NO_AUTOMOUNT = c::at_no_automount

const STATX_BASIC_STATS = c::statx_basic_stats

type PollFd = c::Struct_pollfd

export type Termios = c::Struct_termios

export const IUCLC = c::iuclc

export const OLCUC = c::olcuc

export const TCGETS = c::tcgets

export const TCSETS = c::tcsets

export const XCASE = c::xcase
