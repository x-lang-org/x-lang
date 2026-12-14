// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/lookup_windows.go
module net

import context
import internal.syscall.windows
import os
import runtime
import syscall
import time
import unsafe

// CGO_AVAILABLE set to true to indicate that the cgo resolver
// is available on Windows. Note that on Windows the cgo resolver
// does not actually use cgo.
const CGO_AVAILABLE = true

const DNS_ERROR_RCODE_NAME_ERROR = 9003 as syscall::Errno

const DNS_INFO_NO_RECORDS = 9501 as syscall::Errno

const WSAHOST_NOT_FOUND = 11001 as syscall::Errno

const WSATRY_AGAIN = 11002 as syscall::Errno

const WSATYPE_NOT_FOUND = 10109 as syscall::Errno

function win_error(call: string, err: Error) -> Error {
    when err is {
        WSAHOST_NOT_FOUND | DNS_ERROR_RCODE_NAME_ERROR | DNS_INFO_NO_RECORDS => {
            return err_no_such_host
        }
    }
    return os::new_syscall_error(call, err)
}

function getprotobyname(name: string) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable p: &syscall::Protoent = nil
    (p, err) = syscall::get_proto_by_name(name)
    if err != nil {
        return (0, win_error("getprotobyname", err))
    }
    return (p.proto as integer, nil)
}

// lookup_protocol looks up IP protocol name and returns correspondent protocol number.
function lookup_protocol(ctx: context::Context, name: string) -> (integer, Error) {
    // GetProtoByName return value is stored in thread local storage.
    // Start new os thread before the call to prevent races.
    struct Result {
        proto: integer,
        err: Error,
    }
    let ch = Channel<Result>::new(1)
    concurrently { function() {
        {
            let err = acquire_thread(ctx)
            if err != nil {
                ch.send(Result { err: map_err(err) })
                return
            }
        }
        defer release_thread()
        runtime::lock_os_thread()
        defer runtime::unlock_os_thread()
        let (proto, err) = getprotobyname(name)
        ch.send(Result { proto: proto, err: err })
    }() }
    wait race {
        let mutable r = ch.receive() => {
            if r.err != nil {
                {
                    let (proto, err) = lookup_protocol_map(name)
                    if err == nil {
                        return (proto, nil)
                    }
                }
                r.err = new_dns_error(r.err, name, "")
            }
            return (r.proto, r.err)
        }
        ctx.done().receive() => {
            return (0, new_dns_error(map_err(ctx.err()), name, ""))
        }
    }
}

function (mutable r: &Resolver).lookup_host_inner(ctx: context::Context, name: string) -> ([string], Error) {
    let (ips, err) = r.lookup_ip_inner(ctx, "ip", name)
    if err != nil {
        return (nil, err)
    }
    let mutable addrs = ([string])::with_capacity(ips.length())
    for ip in ips {
        addrs = addrs.appending(ip.string())
    }
    return (addrs, nil)
}

function (mutable r: &Resolver).lookup_ip_inner(ctx: context::Context, network: string, name: string) -> ([IPAddr], Error) {
    {
        let (order, conf) = system_conf().host_lookup_order(r, name)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_ip(ctx, network, name, order, conf)
        }
    }
    let mutable family: int32 = syscall::AF_UNSPEC
    when ip_version(network) is {
        '4' => {
            family = syscall::AF_INET
        }
        '6' => {
            family = syscall::AF_INET6
        }
    }
    let getaddr = function() -> ([IPAddr], Error) {
        {
            let err = acquire_thread(ctx)
            if err != nil {
                return (nil, new_dns_error(map_err(err), name, ""))
            }
        }
        defer release_thread()
        let mutable hints = syscall::AddrinfoW { family: family, socktype: syscall::SOCK_STREAM, protocol: syscall::IPPROTO_IP }
        let mutable result: &syscall::AddrinfoW = nil
        let (name16p, err) = syscall::utf16_ptr_from_string(name)
        if err != nil {
            return (nil, new_dns_error(err, name, ""))
        }
        let dns_conf = get_system_dns_config()
        let start = time::now()
        let mutable e: Error = nil
        {
            let mutable i = 0
            while i < dns_conf.attempts {
                e = syscall::get_addr_info_w(name16p, nil, &hints, &result)
                if e == nil or e != WSATRY_AGAIN or time::since(start) > dns_conf.timeout {
                    break
                }
                i += 1
            }
        }
        if e != nil {
            return (nil, new_dns_error(win_error("getaddrinfow", e), name, ""))
        }
        defer syscall::free_addr_info_w(result)
        let mutable addrs = ([IPAddr])::with_capacity(5)
        while result != nil {
            let addr = result.addr as unsafe::Pointer
            when result.family is {
                syscall::AF_INET => {
                    let a = (addr as &syscall::RawSockaddrInet4).addr
                    addrs = addrs.appending(IPAddr { ip: copy_ip(a[..]) })
                }
                syscall::AF_INET6 => {
                    let a = (addr as &syscall::RawSockaddrInet6).addr
                    let zone = zone_cache.name((addr as &syscall::RawSockaddrInet6).scope_id as integer)
                    addrs = addrs.appending(IPAddr { ip: copy_ip(a[..]), zone: zone })
                }
                _ => {
                    return (nil, new_dns_error(syscall::EWINDOWS, name, ""))
                }
            }
            result = result.next
        }
        return (addrs, nil)
    }
    struct Ret {
        addrs: [IPAddr],
        err: Error,
    }
    let mutable ch: Channel<Ret> = nil
    if ctx.err() == nil {
        ch = Channel<Ret>::new(1)
        concurrently { function() {
            let (addr, err) = getaddr()
            ch.send(Ret { addrs: addr, err: err })
        }() }
    }
    wait race {
        let r = ch.receive() => {
            return (r.addrs, r.err)
        }
        ctx.done().receive() => {
            return (nil, new_dns_error(map_err(ctx.err()), name, ""))
        }
    }
}

function (r: &Resolver).lookup_port_inner(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    if system_conf().must_use_go_resolver(r) {
        return lookup_port_map(network, service)
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return (0, new_dns_error(map_err(err), network + "/" + service, ""))
        }
    }
    defer release_thread()
    let mutable hints = syscall::AddrinfoW {}
    when network is {
        "ip" => {
        }
        "tcp" | "tcp4" | "tcp6" => {
            hints.socktype = syscall::SOCK_STREAM
            hints.protocol = syscall::IPPROTO_TCP
        }
        "udp" | "udp4" | "udp6" => {
            hints.socktype = syscall::SOCK_DGRAM
            hints.protocol = syscall::IPPROTO_UDP
        }
        _ => {
            return (0, &DNSError { err: "unknown network", name: network + "/" + service })
        }
    }
    when ip_version(network) is {
        '4' => {
            hints.family = syscall::AF_INET
        }
        '6' => {
            hints.family = syscall::AF_INET6
        }
    }
    let (servicep, err) = syscall::utf16_ptr_from_string(service)
    if err != nil {
        return (0, new_dns_error(err, network + "/" + service, ""))
    }
    let mutable result: &syscall::AddrinfoW = nil
    let e = syscall::get_addr_info_w(nil, servicep, &hints, &result)
    if e != nil {
        {
            let (port, err) = lookup_port_map(network, service)
            if err == nil {
                return (port, nil)
            }
        }
        if e == WSATYPE_NOT_FOUND or e == WSAHOST_NOT_FOUND {
            return (0, new_dns_error(err_unknown_port, network + "/" + service, ""))
        }
        return (0, new_dns_error(win_error("getaddrinfow", e), network + "/" + service, ""))
    }
    defer syscall::free_addr_info_w(result)
    if result == nil {
        return (0, new_dns_error(syscall::EINVAL, network + "/" + service, ""))
    }
    let addr = result.addr as unsafe::Pointer
    when result.family is {
        syscall::AF_INET => {
            let a = addr as &syscall::RawSockaddrInet4
            return (syscall::ntohs(a.port) as integer, nil)
        }
        syscall::AF_INET6 => {
            let a = addr as &syscall::RawSockaddrInet6
            return (syscall::ntohs(a.port) as integer, nil)
        }
    }
    return (0, new_dns_error(syscall::EINVAL, network + "/" + service, ""))
}

function (mutable r: &Resolver).lookup_cname_inner(ctx: context::Context, name: string) -> (string, Error) {
    {
        let (order, conf) = system_conf().host_lookup_order(r, name)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_cname(ctx, name, order, conf)
        }
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return ("", new_dns_error(map_err(err), name, ""))
        }
    }
    defer release_thread()
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(name, syscall::DNS_TYPE_CNAME, 0, nil, &rec, nil)
    {
        let (errno, ok) = try_as<syscall::Errno>(e)
        if ok and errno == syscall::DNS_INFO_NO_RECORDS {
            return (abs_domain_name(name), nil)
        }
    }
    if e != nil {
        return ("", new_dns_error(win_error("dnsquery", e), name, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let (namep, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return ("", new_dns_error(err, name, ""))
    }
    let resolved = resolve_cname(namep, rec)
    let cname = windows::utf16_ptr_to_string(resolved)
    return (abs_domain_name(cname), nil)
}

function (mutable r: &Resolver).lookup_srv_inner(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_srv(ctx, service, proto, name)
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return ("", nil, new_dns_error(map_err(err), name, ""))
        }
    }
    defer release_thread()
    let mutable target: string = ""
    if service == "" and proto == "" {
        target = name
    } else {
        target = "_" + service + "._" + proto + "." + name
    }
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(target, syscall::DNS_TYPE_SRV, 0, nil, &rec, nil)
    if e != nil {
        return ("", nil, new_dns_error(win_error("dnsquery", e), name, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let mutable srvs = ([&SRV])::with_capacity(10)
    for p in valid_recs(rec, syscall::DNS_TYPE_SRV, target) {
        let v = (&p.data[0]) as unsafe::Pointer as &syscall::DNSSRVData
        srvs = srvs.appending(&SRV {
            target: abs_domain_name(syscall::utf16_to_string((v.target as unsafe::Pointer as &[uint16; 256])[..])),
            port: v.port,
            priority: v.priority,
            weight: v.weight,
        })
    }
    (srvs as ByPriorityWeight).sort()
    return (abs_domain_name(target), srvs, nil)
}

function (mutable r: &Resolver).lookup_mx_inner(ctx: context::Context, name: string) -> ([&MX], Error) {
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_mx(ctx, name)
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return (nil, new_dns_error(map_err(err), name, ""))
        }
    }
    defer release_thread()
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(name, syscall::DNS_TYPE_MX, 0, nil, &rec, nil)
    if e != nil {
        return (nil, new_dns_error(win_error("dnsquery", e), name, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let mutable mxs = ([&MX])::with_capacity(10)
    for p in valid_recs(rec, syscall::DNS_TYPE_MX, name) {
        let v = (&p.data[0]) as unsafe::Pointer as &syscall::DNSMXData
        mxs = mxs.appending(&MX { host: abs_domain_name(windows::utf16_ptr_to_string(v.name_exchange)), pref: v.preference })
    }
    (mxs as ByPref).sort()
    return (mxs, nil)
}

function (mutable r: &Resolver).lookup_ns_inner(ctx: context::Context, name: string) -> ([&NS], Error) {
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_ns(ctx, name)
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return (nil, new_dns_error(map_err(err), name, ""))
        }
    }
    defer release_thread()
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(name, syscall::DNS_TYPE_NS, 0, nil, &rec, nil)
    if e != nil {
        return (nil, new_dns_error(win_error("dnsquery", e), name, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let mutable nss = ([&NS])::with_capacity(10)
    for p in valid_recs(rec, syscall::DNS_TYPE_NS, name) {
        let v = (&p.data[0]) as unsafe::Pointer as &syscall::DNSPTRData
        nss = nss.appending(&NS { host: abs_domain_name(syscall::utf16_to_string((v.host as unsafe::Pointer as &[uint16; 256])[..])) })
    }
    return (nss, nil)
}

function (mutable r: &Resolver).lookup_txt_inner(ctx: context::Context, name: string) -> ([string], Error) {
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_txt(ctx, name)
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return (nil, new_dns_error(map_err(err), name, ""))
        }
    }
    defer release_thread()
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(name, syscall::DNS_TYPE_TEXT, 0, nil, &rec, nil)
    if e != nil {
        return (nil, new_dns_error(win_error("dnsquery", e), name, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let mutable txts = ([string])::with_capacity(10)
    for p in valid_recs(rec, syscall::DNS_TYPE_TEXT, name) {
        let mutable d = (&p.data[0]) as unsafe::Pointer as &syscall::DNSTXTData
        let mutable s = ""
        for v in ((&d.string_array[0]) as unsafe::Pointer as &[&uint16; 1 << 10])[..<d.string_count].clip() {
            s += windows::utf16_ptr_to_string(v)
        }
        txts = txts.appending(s)
    }
    return (txts, nil)
}

function (mutable r: &Resolver).lookup_addr_inner(ctx: context::Context, addr: string) -> ([string], Error) {
    {
        let (order, conf) = system_conf().addr_lookup_order(r, addr)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_ptr(ctx, addr, order, conf)
        }
    }
    {
        let err = acquire_thread(ctx)
        if err != nil {
            return (nil, new_dns_error(map_err(err), addr, ""))
        }
    }
    defer release_thread()
    let (arpa, err) = reverseaddr(addr)
    if err != nil {
        return (nil, err)
    }
    let mutable rec: &syscall::DNSRecord = nil
    let e = syscall::dns_query(arpa, syscall::DNS_TYPE_PTR, 0, nil, &rec, nil)
    if e != nil {
        return (nil, new_dns_error(win_error("dnsquery", e), addr, ""))
    }
    defer syscall::dns_record_list_free(rec, 1)
    let mutable ptrs = ([string])::with_capacity(10)
    for p in valid_recs(rec, syscall::DNS_TYPE_PTR, arpa) {
        let v = (&p.data[0]) as unsafe::Pointer as &syscall::DNSPTRData
        ptrs = ptrs.appending(abs_domain_name(windows::utf16_ptr_to_string(v.host)))
    }
    return (ptrs, nil)
}

const DNS_SECTION_MASK = 0x0003

// returns only results applicable to name and resolves CNAME entries.
function valid_recs(r: &syscall::DNSRecord, dnstype: uint16, name: string) -> [&syscall::DNSRecord] {
    let (mutable cname, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return nil
    }
    if dnstype != syscall::DNS_TYPE_CNAME {
        cname = resolve_cname(cname, r)
    }
    let mutable rec = ([&syscall::DNSRecord])::with_capacity(10)
    {
        let mutable p = r
        while p != nil {
            if p.dw & DNS_SECTION_MASK != syscall::DNS_SECTION_ANSWER and p.dw & DNS_SECTION_MASK != syscall::DNS_SECTION_QUESTION {
                p = p.next
                continue
            }
            if p.type != dnstype {
                p = p.next
                continue
            }
            if not syscall::dns_name_compare(cname, p.name) {
                p = p.next
                continue
            }
            rec = rec.appending(p)
            p = p.next
        }
    }
    return rec
}

// returns the last CNAME in chain.
function resolve_cname(mutable name: &uint16, r: &syscall::DNSRecord) -> &uint16 {
    label 'cname:
    let mutable cnameloop = 0
    while cnameloop < 10 {
        {
            let mutable p = r
            while p != nil {
                if p.dw & DNS_SECTION_MASK != syscall::DNS_SECTION_ANSWER {
                    p = p.next
                    continue
                }
                if p.type != syscall::DNS_TYPE_CNAME {
                    p = p.next
                    continue
                }
                if not syscall::dns_name_compare(name, p.name) {
                    p = p.next
                    continue
                }
                name = ((&p.data[0]) as unsafe::Pointer as &syscall::DNSPTRData).host
                cnameloop += 1
                continue 'cname
                p = p.next
            }
        }
        break
        cnameloop += 1
    }
    return name
}

// concurrent_threads_limit returns the number of threads we permit to
// run concurrently doing DNS lookups.
function concurrent_threads_limit() -> integer {
    return 500
}
