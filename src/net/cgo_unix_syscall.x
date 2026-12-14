// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !netgo && darwin

// Translated from go1.27.5 src/net/cgo_unix_syscall.go
module net

import internal.syscall.unix
import runtime
import syscall
import unsafe

const C_AF_INET = syscall::AF_INET

const C_AF_INET6 = syscall::AF_INET6

const C_AF_UNSPEC = syscall::AF_UNSPEC

const C_EAI_ADDRFAMILY = unix::EAI_ADDRFAMILY

const C_EAI_AGAIN = unix::EAI_AGAIN

const C_EAI_NONAME = unix::EAI_NONAME

const C_EAI_SERVICE = unix::EAI_SERVICE

const C_EAI_NODATA = unix::EAI_NODATA

const C_EAI_OVERFLOW = unix::EAI_OVERFLOW

const C_EAI_SYSTEM = unix::EAI_SYSTEM

const C_IPPROTO_TCP = syscall::IPPROTO_TCP

const C_IPPROTO_UDP = syscall::IPPROTO_UDP

const C_SOCK_DGRAM = syscall::SOCK_DGRAM

const C_SOCK_STREAM = syscall::SOCK_STREAM

alias C_char = byte

alias C_int = int32

alias C_uchar = byte

alias C_uint = uint32

alias C_socklen_t = integer

alias C_struct___res_state = unix::ResState

alias C_struct_addrinfo = unix::Addrinfo

alias C_struct_sockaddr = syscall::RawSockaddr

function c_free(p: unsafe::Pointer) {
    runtime::keep_alive(p)
}

function c_malloc(mutable n: uintptr) -> unsafe::Pointer {
    if n <= 0 {
        n = 1
    }
    return (&([byte])::with_length(n)[0]) as unsafe::Pointer
}

function c_ai_addr(mutable ai: &C_struct_addrinfo) -> &&C_struct_sockaddr {
    return &ai.addr
}

function c_ai_family(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.family
}

function c_ai_flags(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.flags
}

function c_ai_next(mutable ai: &C_struct_addrinfo) -> &&C_struct_addrinfo {
    return &ai.next
}

function c_ai_protocol(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.protocol
}

function c_ai_socktype(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.socktype
}

function c_freeaddrinfo(ai: &C_struct_addrinfo) {
    unix::freeaddrinfo(ai)
}

function c_gai_strerror(eai: C_int) -> string {
    return unix::gai_strerror(eai as integer)
}

function c_getaddrinfo(hostname: &byte, servname: &byte, hints: &C_struct_addrinfo, res: &&C_struct_addrinfo) -> (integer, Error) {
    return unix::getaddrinfo(hostname, servname, hints, res)
}

function c_res_ninit(state: &C_struct___res_state) -> Error {
    unix::res_ninit(state)
    return nil
}

function c_res_nsearch(state: &C_struct___res_state, dname: &C_char, class_val: integer, typ: integer, ans: &C_char, anslen: integer) -> integer {
    let (x, _) = unix::res_nsearch(state, dname, class_val, typ, ans, anslen)
    return x
}

function c_res_nclose(state: &C_struct___res_state) {
    unix::res_nclose(state)
}

function cgo_nameinfo_ptr(mutable b: [byte], sa: &syscall::RawSockaddr, salen: integer) -> (integer, Error) {
    return unix::getnameinfo(sa, salen, &b[0], b.length(), nil, 0, unix::NI_NAMEREQD)
}

function cgo_sockaddr_inet4(ip: IP) -> &syscall::RawSockaddr {
    let mutable sa = syscall::RawSockaddrInet4 { len: syscall::SIZEOF_SOCKADDR_INET4, family: syscall::AF_INET }
    sa.addr[..].copy_from(ip)
    return (&sa) as unsafe::Pointer as &syscall::RawSockaddr
}

function cgo_sockaddr_inet6(ip: IP, zone: integer) -> &syscall::RawSockaddr {
    let mutable sa = syscall::RawSockaddrInet6 { len: syscall::SIZEOF_SOCKADDR_INET6, family: syscall::AF_INET6, scope_id: zone as uint32 }
    sa.addr[..].copy_from(ip)
    return (&sa) as unsafe::Pointer as &syscall::RawSockaddr
}
