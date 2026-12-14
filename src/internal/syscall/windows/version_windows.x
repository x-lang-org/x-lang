// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/version_windows.go
module windows

import errors
import sync
import syscall
import unsafe

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/ns-wdm-_osversioninfoexw
struct OSVERSIONINFOEXW {
    os_version_info_size: uint32,
    major_version: uint32,
    minor_version: uint32,
    build_number: uint32,
    platform_id: uint32,
    csd_version: [uint16; 128],
    service_pack_major: uint16,
    service_pack_minor: uint16,
    suite_mask: uint16,
    product_type: byte,
    reserved: byte,
}

//go:linkname get_version_info internal/syscall/windows.getVersionInfo
// Retrieves version information of the current Windows OS
// from the RtlGetVersion API.
function get_version_info() -> &OSVERSIONINFOEXW {
    let mutable info = OSVERSIONINFOEXW {}
    info.os_version_info_size = unsafe::sizeof(info) as uint32
    rtl_get_version(&info)
    return &info
}

//go:linkname version internal/syscall/windows.Version
// version retrieves the major, minor, and build version numbers
// of the current Windows OS from the RtlGetVersion API.
export function version() -> (uint32, uint32, uint32) {
    let info = get_version_info()
    return (info.major_version, info.minor_version, info.build_number)
}

//go:linkname support_unlimited_transmit_file internal/syscall/windows.SupportUnlimitedTransmitFile
// support_unlimited_transmit_file indicates whether the current
// Windows version's TransmitFile function imposes any
// concurrent operation limits.
// Workstation and client versions of Windows limit the number
// of concurrent TransmitFile operations allowed on the system
// to a maximum of two. Please see:
// https://learn.microsoft.com/en-us/windows/win32/api/mswsock/nf-mswsock-transmitfile
// https://golang.org/issue/73746
export let support_unlimited_transmit_file = sync::once_value(function() -> boolean {
    let info = get_version_info()
    return info.product_type != VER_NT_WORKSTATION
})

//go:linkname support_tcp_keep_alive_idle_inner internal/syscall/windows.supportTCPKeepAliveIdle
let mutable support_tcp_keep_alive_idle_inner: boolean

//go:linkname support_tcp_keep_alive_interval_inner internal/syscall/windows.supportTCPKeepAliveInterval
let mutable support_tcp_keep_alive_interval_inner: boolean

//go:linkname support_tcp_keep_alive_count_inner internal/syscall/windows.supportTCPKeepAliveCount
let mutable support_tcp_keep_alive_count_inner: boolean

//go:linkname init_tcp_keep_alive internal/syscall/windows.initTCPKeepAlive
let init_tcp_keep_alive = sync::once_func(function() {
    let (s, err) = wsa_socket(syscall::AF_INET, syscall::SOCK_STREAM, syscall::IPPROTO_TCP, nil, 0, WSA_FLAG_NO_HANDLE_INHERIT)
    if err != nil {
        let (major, _, build) = version()
        support_tcp_keep_alive_idle_inner = major >= 10 and build >= 16299
        support_tcp_keep_alive_interval_inner = major >= 10 and build >= 16299
        support_tcp_keep_alive_count_inner = major >= 10 and build >= 15063
        return
    }
    defer syscall::closesocket(s)
    let opt_supported = function(opt: integer) -> boolean {
        let err = syscall::setsockopt_int(s, syscall::IPPROTO_TCP, opt, 1)
        return not errors::is(err, syscall::WSAENOPROTOOPT)
    }
    support_tcp_keep_alive_idle_inner = opt_supported(TCP_KEEPIDLE)
    support_tcp_keep_alive_interval_inner = opt_supported(TCP_KEEPINTVL)
    support_tcp_keep_alive_count_inner = opt_supported(TCP_KEEPCNT)
})

//go:linkname support_tcp_keep_alive_idle internal/syscall/windows.SupportTCPKeepAliveIdle
// support_tcp_keep_alive_idle indicates whether TCP_KEEPIDLE is supported.
// The minimal requirement is Windows 10.0.16299.
export function support_tcp_keep_alive_idle() -> boolean {
    init_tcp_keep_alive()
    return support_tcp_keep_alive_idle_inner
}

//go:linkname support_tcp_keep_alive_interval internal/syscall/windows.SupportTCPKeepAliveInterval
// support_tcp_keep_alive_interval indicates whether TCP_KEEPINTVL is supported.
// The minimal requirement is Windows 10.0.16299.
export function support_tcp_keep_alive_interval() -> boolean {
    init_tcp_keep_alive()
    return support_tcp_keep_alive_interval_inner
}

//go:linkname support_tcp_keep_alive_count internal/syscall/windows.SupportTCPKeepAliveCount
// support_tcp_keep_alive_count indicates whether TCP_KEEPCNT is supported.
// supports TCP_KEEPCNT.
// The minimal requirement is Windows 10.0.15063.
export function support_tcp_keep_alive_count() -> boolean {
    init_tcp_keep_alive()
    return support_tcp_keep_alive_count_inner
}

//go:linkname support_tcp_initial_rto_no_syn_retransmissions internal/syscall/windows.SupportTCPInitialRTONoSYNRetransmissions
// support_tcp_initial_rto_no_syn_retransmissions indicates whether the current
// Windows version supports the TCP_INITIAL_RTO_NO_SYN_RETRANSMISSIONS.
// The minimal requirement is Windows 10.0.16299.
export let support_tcp_initial_rto_no_syn_retransmissions = sync::once_value(function() -> boolean {
    let (major, _, build) = version()
    return major >= 10 and build >= 16299
})

//go:linkname support_unix_socket internal/syscall/windows.SupportUnixSocket
// support_unix_socket indicates whether the current Windows version supports
// Unix Domain Sockets.
// The minimal requirement is Windows 10.0.17063.
export let support_unix_socket = sync::once_value(function() -> boolean {
    let mutable size: uint32 = 0
    (_, _) = syscall::wsa_enum_protocols(nil, nil, &size)
    let mutable n = (size as int32) / (unsafe::sizeof(syscall::WSAProtocolInfo {}) as int32)
    let mutable buf = ([syscall::WSAProtocolInfo])::with_length(n)
    let mutable err: Error = nil
    (n, err) = syscall::wsa_enum_protocols(nil, &buf[0], &size)
    if err != nil {
        return false
    }
    {
        let mutable i = 0 as int32
        while i < n {
            if buf[i].address_family == syscall::AF_UNIX {
                return true
            }
            i += 1
        }
    }
    return false
})
