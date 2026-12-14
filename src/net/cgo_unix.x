// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is called cgo_unix.go, but to allow syscalls-to-libc-based
// implementations to share the code, it does not use cgo directly.
// Instead of C.foo it uses _C_foo, which is defined in either
// cgo_unix_cgo.go or cgo_unix_syscall.go
//go:build !netgo && ((cgo && unix) || darwin)

// Translated from go1.27.5 src/net/cgo_unix.go
module net

import context
import errors
import internal.bytealg
import net.netip
import runtime
import syscall
import unsafe
import "golang.org/x/net/dns/dnsmessage"

// CGO_AVAILABLE set to true to indicate that the cgo resolver
// is available on this system.
const CGO_AVAILABLE = true

// An addrinfoErrno represents a getaddrinfo, getnameinfo-specific
// error number. It's a signed number and a zero value is a non-error
// by convention.
type AddrinfoErrno = integer

export function (eai: AddrinfoErrno).error() -> string {
    return c_gai_strerror(eai as C_int)
}

export function (eai: AddrinfoErrno).temporary() -> boolean {
    return eai == C_EAI_AGAIN
}

export function (eai: AddrinfoErrno).timeout() -> boolean {
    return false
}

// AddrinfoErrno.is_addrinfo_errno is just for testing purposes.
function (eai: AddrinfoErrno).is_addrinfo_errno() {
}

// do_blocking_with_ctx executes a blocking function in a separate task when the provided
// context is cancellable. It is intended for use with calls that don't support context
// cancellation (cgo, syscalls). blocking func may still be running after this function finishes.
// For the duration of the execution of the blocking function, the thread is 'acquired' using `acquire_thread`,
// blocking might not be executed when the context gets canceled early.
function do_blocking_with_ctx<T>(ctx: context::Context, lookup_name: string, blocking: () -> (T, Error)) -> (T, Error) {
    {
        let err = acquire_thread(ctx)
        if err != nil {
            let zero: T = T::zero()
            return (zero, new_dns_error(map_err(err), lookup_name, ""))
        }
    }
    if ctx.done() == nil {
        defer release_thread()
        return blocking()
    }
    struct Result {
        res: T,
        err: Error,
    }
    let res = Channel<Result>::new(1)
    concurrently { function() {
        defer release_thread()
        let mutable r = Result {}
        (r.res, r.err) = blocking()
        res.send(r)
    }() }
    wait race {
        let r = res.receive() => {
            return (r.res, r.err)
        }
        ctx.done().receive() => {
            let zero: T = T::zero()
            return (zero, new_dns_error(map_err(ctx.err()), lookup_name, ""))
        }
    }
}

function cgo_lookup_host(ctx: context::Context, name: string) -> ([string], Error) {
    let mutable hosts: [string] = nil
    let mutable err: Error = nil
    let mutable addrs: [IPAddr] = nil
    (addrs, err) = cgo_lookup_ip(ctx, "ip", name)
    if err != nil {
        return (nil, err)
    }
    for addr in addrs {
        hosts = hosts.appending(addr.string())
    }
    return (hosts, nil)
}

function cgo_lookup_port(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    let mutable hints = C_struct_addrinfo {}
    when network is {
        "ip" => {
        }
        "tcp" | "tcp4" | "tcp6" => {
            *c_ai_socktype(&hints) = C_SOCK_STREAM
            *c_ai_protocol(&hints) = C_IPPROTO_TCP
        }
        "udp" | "udp4" | "udp6" => {
            *c_ai_socktype(&hints) = C_SOCK_DGRAM
            *c_ai_protocol(&hints) = C_IPPROTO_UDP
        }
        _ => {
            return (0, &DNSError { err: "unknown network", name: network + "/" + service })
        }
    }
    when ip_version(network) is {
        '4' => {
            *c_ai_family(&hints) = C_AF_INET
        }
        '6' => {
            *c_ai_family(&hints) = C_AF_INET6
        }
    }
    return do_blocking_with_ctx(ctx, network + "/" + service, function() -> (integer, Error) {
        return cgo_lookup_service_port(&hints, network, service)
    })
}

function cgo_lookup_service_port(hints: &C_struct_addrinfo, network: string, service: string) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable cservice: [byte] = nil
    (cservice, err) = syscall::byte_slice_from_string(service)
    if err != nil {
        return (0, &DNSError { err: err.error(), name: network + "/" + service })
    }
    for (i, b) in cservice[..<service.length()] {
        cservice[i] = lower_ascii(b)
    }
    let mutable res: &C_struct_addrinfo = nil
    let mutable gerrno: integer = 0
    (gerrno, err) = c_getaddrinfo(nil, (&cservice[0]) as unsafe::Pointer as &C_char, hints, &res)
    if gerrno != 0 {
        when gerrno is {
            C_EAI_SYSTEM => {
                if err == nil {
                    err = syscall::EMFILE
                }
                return (0, new_dns_error(err, network + "/" + service, ""))
            }
            C_EAI_SERVICE | C_EAI_NONAME => {
                return (0, new_dns_error(err_unknown_port, network + "/" + service, ""))
            }
            _ => {
                return (0, new_dns_error(gerrno as AddrinfoErrno, network + "/" + service, ""))
            }
        }
    }
    defer c_freeaddrinfo(res)
    {
        let mutable r = res
        while r != nil {
            when *c_ai_family(r) is {
                C_AF_INET => {
                    let mutable sa = (*c_ai_addr(r)) as unsafe::Pointer as &syscall::RawSockaddrInet4
                    let p = (&sa.port) as unsafe::Pointer as &[byte; 2]
                    return (((p[0] as integer) << 8) | (p[1] as integer), nil)
                }
                C_AF_INET6 => {
                    let mutable sa = (*c_ai_addr(r)) as unsafe::Pointer as &syscall::RawSockaddrInet6
                    let p = (&sa.port) as unsafe::Pointer as &[byte; 2]
                    return (((p[0] as integer) << 8) | (p[1] as integer), nil)
                }
            }
            r = *c_ai_next(r)
        }
    }
    return (0, new_dns_error(err_unknown_port, network + "/" + service, ""))
}

function cgo_lookup_host_ip(network: string, name: string) -> ([IPAddr], Error) {
    let mutable addrs: [IPAddr] = nil
    let mutable err: Error = nil
    let mutable hints = C_struct_addrinfo {}
    *c_ai_flags(&hints) = CGO_ADDR_INFO_FLAGS
    *c_ai_socktype(&hints) = C_SOCK_STREAM
    *c_ai_family(&hints) = C_AF_UNSPEC
    when ip_version(network) is {
        '4' => {
            *c_ai_family(&hints) = C_AF_INET
        }
        '6' => {
            *c_ai_family(&hints) = C_AF_INET6
        }
    }
    let mutable h: &byte = nil
    (h, err) = syscall::byte_ptr_from_string(name)
    if err != nil {
        return (nil, &DNSError { err: err.error(), name: name })
    }
    let mutable res: &C_struct_addrinfo = nil
    let mutable gerrno: integer = 0
    (gerrno, err) = c_getaddrinfo(h as unsafe::Pointer as &C_char, nil, &hints, &res)
    if gerrno != 0 {
        when gerrno is {
            C_EAI_SYSTEM => {
                if err == nil {
                    err = syscall::EMFILE
                }
                return (nil, new_dns_error(err, name, ""))
            }
            C_EAI_NONAME | C_EAI_NODATA => {
                return (nil, new_dns_error(err_no_such_host, name, ""))
            }
            C_EAI_ADDRFAMILY => {
                if runtime::GOOS == "freebsd" {
                    return (nil, new_dns_error(err_no_such_host, name, ""))
                }
                {
                    return (nil, new_dns_error(gerrno as AddrinfoErrno, name, ""))
                }
            }
            _ => {
                return (nil, new_dns_error(gerrno as AddrinfoErrno, name, ""))
            }
        }
    }
    defer c_freeaddrinfo(res)
    {
        let mutable r = res
        while r != nil {
            if *c_ai_socktype(r) != C_SOCK_STREAM {
                r = *c_ai_next(r)
                continue
            }
            when *c_ai_family(r) is {
                C_AF_INET => {
                    let sa = (*c_ai_addr(r)) as unsafe::Pointer as &syscall::RawSockaddrInet4
                    let addr = IPAddr { ip: copy_ip(sa.addr[..]) }
                    addrs = addrs.appending(addr)
                }
                C_AF_INET6 => {
                    let sa = (*c_ai_addr(r)) as unsafe::Pointer as &syscall::RawSockaddrInet6
                    let addr = IPAddr { ip: copy_ip(sa.addr[..]), zone: zone_cache.name(sa.scope_id as integer) }
                    addrs = addrs.appending(addr)
                }
            }
            r = *c_ai_next(r)
        }
    }
    return (addrs, nil)
}

function cgo_lookup_ip(ctx: context::Context, network: string, name: string) -> ([IPAddr], Error) {
    return do_blocking_with_ctx(ctx, name, function() -> ([IPAddr], Error) {
        return cgo_lookup_host_ip(network, name)
    })
}

const NAMEINFO_LEN = 64

const MAX_NAMEINFO_LEN = 4096

function cgo_lookup_ptr(ctx: context::Context, addr: string) -> ([string], Error) {
    let mutable err: Error = nil
    let mutable ip = netip::Addr {}
    (ip, err) = netip::parse_addr(addr)
    if err != nil {
        return (nil, &DNSError { err: "invalid address", name: addr })
    }
    let (sa, salen) = cgo_sockaddr(ip.as_slice() as IP, ip.zone())
    if sa == nil {
        return (nil, &DNSError { err: "invalid address " + ip.string(), name: addr })
    }
    return do_blocking_with_ctx(ctx, addr, function() -> ([string], Error) {
        return cgo_lookup_addr_ptr(addr, sa, salen)
    })
}

function cgo_lookup_addr_ptr(addr: string, sa: &C_struct_sockaddr, salen: C_socklen_t) -> ([string], Error) {
    let mutable err: Error = nil
    let mutable gerrno: integer = 0
    let mutable b: [byte] = nil
    {
        let mutable l = NAMEINFO_LEN
        while l <= MAX_NAMEINFO_LEN {
            b = ([byte])::with_length(l)
            (gerrno, err) = cgo_nameinfo_ptr(b, sa, salen)
            if gerrno == 0 or gerrno != C_EAI_OVERFLOW {
                break
            }
            l *= 2
        }
    }
    if gerrno != 0 {
        when gerrno is {
            C_EAI_SYSTEM => {
                if err == nil {
                    err = syscall::EMFILE
                }
                return (nil, new_dns_error(err, addr, ""))
            }
            C_EAI_NONAME => {
                return (nil, new_dns_error(err_no_such_host, addr, ""))
            }
            _ => {
                return (nil, new_dns_error(gerrno as AddrinfoErrno, addr, ""))
            }
        }
    }
    {
        let i = bytealg::index_byte(b, 0)
        if i != -1 {
            b = b[..<i]
        }
    }
    return ([abs_domain_name(b as string)], nil)
}

function cgo_sockaddr(ip: IP, zone: string) -> (&C_struct_sockaddr, C_socklen_t) {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return (cgo_sockaddr_inet4(ip4), syscall::SIZEOF_SOCKADDR_INET4 as C_socklen_t)
        }
    }
    {
        let ip6 = ip.to16()
        if ip6 != nil {
            return (cgo_sockaddr_inet6(ip6, zone_cache.index(zone)), syscall::SIZEOF_SOCKADDR_INET6 as C_socklen_t)
        }
    }
    return (nil, 0)
}

function cgo_lookup_cname(ctx: context::Context, name: string) -> (string, Error) {
    let mutable cname: string = ""
    let mutable err: Error = nil
    let mutable resources: [dnsmessage::Resource] = nil
    (resources, err) = res_search(ctx, name, dnsmessage::TYPE_CNAME as integer, dnsmessage::CLASS_INET as integer)
    if err != nil {
        return ("", err)
    }
    (cname, err) = parse_cname_from_resources(resources)
    if err != nil {
        return ("", err)
    }
    return (cname, nil)
}

// res_search will make a call to the 'res_nsearch' routine in the C library
// and parse the output as a slice of DNS resources.
function res_search(ctx: context::Context, hostname: string, rtype: integer, class_val: integer) -> ([dnsmessage::Resource], Error) {
    return do_blocking_with_ctx(ctx, hostname, function() -> ([dnsmessage::Resource], Error) {
        return cgo_res_search(hostname, rtype, class_val)
    })
}

function cgo_res_search(hostname: string, rtype: integer, class_val: integer) -> ([dnsmessage::Resource], Error) {
    let res_state_size = unsafe::sizeof(C_struct___res_state {})
    let mutable state: &C_struct___res_state = nil
    if res_state_size > 0 {
        let mem = c_malloc(res_state_size)
        defer c_free(mem)
        let mutable mem_slice = unsafe::slice(mem as &byte, res_state_size)
        mem_slice.clear()
        state = (&mem_slice[0]) as unsafe::Pointer as &C_struct___res_state
    }
    {
        let err = c_res_ninit(state)
        if err != nil {
            return (nil, errors::new("res_ninit failure: " + err.error()))
        }
    }
    defer c_res_nclose(state)
    let mutable buf_size = MAX_DNS_PACKET_SIZE
    let mutable buf = c_malloc(buf_size as uintptr) as &C_uchar
    defer function() {
        c_free(buf as unsafe::Pointer)
    }()
    let (s, mutable err) = syscall::byte_ptr_from_string(hostname)
    if err != nil {
        return (nil, err)
    }
    let mutable size: integer = 0
    loop {
        size = c_res_nsearch(state, s as unsafe::Pointer as &C_char, class_val, rtype, buf, buf_size)
        if size <= 0 or size > 0xffff {
            return (nil, errors::new("res_nsearch failure"))
        }
        if size <= buf_size {
            break
        }
        c_free(buf as unsafe::Pointer)
        buf_size = size
        buf = c_malloc(buf_size as uintptr) as &C_uchar
    }
    let mutable p = dnsmessage::Parser {}
    {
        let (_, err) = p.start(unsafe::slice(buf as unsafe::Pointer as &byte, size))
        if err != nil {
            return (nil, err)
        }
    }
    p.skip_all_questions()
    let mutable resources: [dnsmessage::Resource] = nil
    (resources, err) = p.all_answers()
    if err != nil {
        return (nil, err)
    }
    return (resources, nil)
}
