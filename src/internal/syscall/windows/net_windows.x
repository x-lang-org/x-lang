// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/net_windows.go
module windows

import syscall
import unsafe as _

//go:linkname wsa_sendto_inet4 syscall.wsaSendtoInet4
//go:noescape
export extern function wsa_sendto_inet4(s: syscall::Handle, bufs: &syscall::WSABuf, bufcnt: uint32, sent: &uint32, flags: uint32, to: &syscall::SockaddrInet4, overlapped: &syscall::Overlapped, croutine: &byte) -> Error

//go:linkname wsa_sendto_inet6 syscall.wsaSendtoInet6
//go:noescape
export extern function wsa_sendto_inet6(s: syscall::Handle, bufs: &syscall::WSABuf, bufcnt: uint32, sent: &uint32, flags: uint32, to: &syscall::SockaddrInet6, overlapped: &syscall::Overlapped, croutine: &byte) -> Error

export const SO_TYPE = 0x1008

export const SO_PROTOCOL_INFOW = 0x2005

export const SIO_TCP_INITIAL_RTO = syscall::IOC_IN | syscall::IOC_VENDOR | 17

export const TCP_INITIAL_RTO_UNSPECIFIED_RTT = ~(0 as uint16)

export const TCP_INITIAL_RTO_NO_SYN_RETRANSMISSIONS = ~(1 as uint8)

export struct TCP_INITIAL_RTO_PARAMETERS {
    export rtt: uint16,
    export max_syn_retransmissions: uint8,
}
