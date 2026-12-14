// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !netgo && unix && !darwin

// Translated from go1.27.5 src/net/cgo_unix_cgo.go
module net

import "C" as c
import unsafe

const C_AF_INET = c::af_inet

const C_AF_INET6 = c::af_inet6

const C_AF_UNSPEC = c::af_unspec

const C_EAI_ADDRFAMILY = c::eai_addrfamily

const C_EAI_AGAIN = c::eai_again

const C_EAI_NODATA = c::eai_nodata

const C_EAI_NONAME = c::eai_noname

const C_EAI_SERVICE = c::eai_service

const C_EAI_OVERFLOW = c::eai_overflow

const C_EAI_SYSTEM = c::eai_system

const C_IPPROTO_TCP = c::ipproto_tcp

const C_IPPROTO_UDP = c::ipproto_udp

const C_SOCK_DGRAM = c::sock_dgram

const C_SOCK_STREAM = c::sock_stream

alias C_char = c::Char

alias C_uchar = c::Uchar

alias C_int = c::Int

alias C_uint = c::Uint

alias C_socklen_t = c::Socklen_t

alias C_struct_addrinfo = c::Struct_addrinfo

alias C_struct_sockaddr = c::Struct_sockaddr

function c_malloc(n: uintptr) -> unsafe::Pointer {
    return c::malloc(c::size_t(n))
}

function c_free(p: unsafe::Pointer) {
    c::free(p)
}

function c_ai_addr(mutable ai: &C_struct_addrinfo) -> &&C_struct_sockaddr {
    return &ai.ai_addr
}

function c_ai_family(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.ai_family
}

function c_ai_flags(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.ai_flags
}

function c_ai_next(mutable ai: &C_struct_addrinfo) -> &&C_struct_addrinfo {
    return &ai.ai_next
}

function c_ai_protocol(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.ai_protocol
}

function c_ai_socktype(mutable ai: &C_struct_addrinfo) -> &C_int {
    return &ai.ai_socktype
}

function c_freeaddrinfo(ai: &C_struct_addrinfo) {
    c::freeaddrinfo(ai)
}

function c_gai_strerror(eai: C_int) -> string {
    return c::go_string(c::gai_strerror(eai))
}

function c_getaddrinfo(hostname: &C_char, servname: &C_char, hints: &C_struct_addrinfo, res: &&C_struct_addrinfo) -> (integer, Error) {
    let (x, err) = c::getaddrinfo(hostname, servname, hints, res)
    return (x as integer, err)
}
