// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/lookup_plan9.go
module net

import context
import errors
import internal.bytealg
import internal.strconv
import internal.stringslite
import io
import os

// CGO_AVAILABLE set to true to indicate that the cgo resolver
// is available on Plan 9. Note that on Plan 9 the cgo resolver
// does not actually use cgo.
const CGO_AVAILABLE = true

function query(ctx: context::Context, filename: string, query: string, buf_size: integer) -> ([string], Error) {
    let query_addrs = function() -> ([string], Error) {
        let mutable addrs: [string] = nil
        let mutable err: Error = nil
        let mutable file: &os::File = nil
        (file, err) = os::open_file(filename, os::O_RDWR, 0)
        if err != nil {
            return (nil, err)
        }
        defer file.close()
        (_, err) = file.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
        (_, err) = file.write_string(query)
        if err != nil {
            return (nil, err)
        }
        (_, err) = file.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
        let buf = ([byte])::with_length(buf_size)
        loop {
            let (n, _) = file.read(buf)
            if n <= 0 {
                break
            }
            addrs = addrs.appending(buf[..<n] as string)
        }
        return (addrs, nil)
    }
    struct Ret {
        addrs: [string],
        err: Error,
    }
    let ch = Channel<Ret>::new(1)
    concurrently { function() {
        let (addrs, err) = query_addrs()
        ch.send(Ret { addrs: addrs, err: err })
    }() }
    wait race {
        let r = ch.receive() => {
            return (r.addrs, r.err)
        }
        ctx.done().receive() => {
            return (nil, map_err(ctx.err()))
        }
    }
}

function query_cs(ctx: context::Context, mutable net: string, mutable host: string, service: string) -> ([string], Error) {
    when net is {
        "tcp4" | "tcp6" => {
            net = "tcp"
        }
        "udp4" | "udp6" => {
            net = "udp"
        }
    }
    if host == "" {
        host = "*"
    }
    return query(ctx, netdir + "/cs", net + "!" + host + "!" + service, 128)
}

function query_cs1(ctx: context::Context, net: string, ip: IP, port: integer) -> (string, string, Error) {
    let mutable clone: string = ""
    let mutable dest: string = ""
    let mutable err: Error = nil
    let mutable ips = "*"
    if ip.length() != 0 and not ip.is_unspecified() {
        ips = ip.string()
    }
    let mutable lines: [string] = nil
    (lines, err) = query_cs(ctx, net, ips, strconv::itoa(port))
    if err != nil {
        return (clone, dest, err)
    }
    let f = get_fields(lines[0])
    if f.length() < 2 {
        return ("", "", errors::new("bad response from ndb/cs"))
    }
    (clone, dest) = (f[0], f[1])
    return (clone, dest, err)
}

function query_dns(ctx: context::Context, addr: string, typ: string) -> ([string], Error) {
    return query(ctx, netdir + "/dns", addr + " " + typ, 1024)
}

function handle_plan9_dns_error(mutable err: Error, name: string) -> Error {
    if stringslite::has_suffix(err.error(), "dns: name does not exist") or stringslite::has_suffix(err.error(), "dns: resource does not exist; negrcode 0") or stringslite::has_suffix(err.error(), "dns: resource does not exist; negrcode") or stringslite::has_suffix(err.error(), "dns failure") {
        err = err_no_such_host
    }
    return new_dns_error(err, name, "")
}

// to_lower returns a lower-case version of in. Restricting us to
// ASCII is sufficient to handle the IP protocol names and allow
// us to not depend on the strings and unicode packages.
function to_lower(in: string) -> string {
    for c in in {
        if 'A' <= c and c <= 'Z' {
            let mutable out = in as [byte]
            {
                let mutable i = 0
                while i < in.length() {
                    let mutable c = in[i]
                    if 'A' <= c and c <= 'Z' {
                        c += 'a' - 'A'
                    }
                    out[i] = c
                    i += 1
                }
            }
            return out as string
        }
    }
    return in
}

// lookup_protocol looks up IP protocol name and returns
// the corresponding protocol number.
function lookup_protocol(ctx: context::Context, name: string) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable lines: [string] = nil
    (lines, err) = query(ctx, netdir + "/cs", "!protocol=" + to_lower(name), 128)
    if err != nil {
        return (0, new_dns_error(err, name, ""))
    }
    if lines.length() == 0 {
        return (0, name as UnknownNetworkError)
    }
    let f = get_fields(lines[0])
    if f.length() < 2 {
        return (0, name as UnknownNetworkError)
    }
    let s = f[1]
    {
        let (n, _, ok) = dtoi(s[bytealg::index_byte_string(s, '=') + 1..])
        if ok {
            return (n, nil)
        }
    }
    return (0, name as UnknownNetworkError)
}

function (&Resolver).lookup_host_inner(ctx: context::Context, host: string) -> ([string], Error) {
    let mutable addrs: [string] = nil
    let mutable err: Error = nil
    let mutable lines: [string] = nil
    (lines, err) = query_cs(ctx, "net", host, "1")
    if err != nil {
        return (nil, handle_plan9_dns_error(err, host))
    }
    label 'loop:
    for line in lines {
        let f = get_fields(line)
        if f.length() < 2 {
            continue
        }
        let mutable addr = f[1]
        {
            let i = bytealg::index_byte_string(addr, '!')
            if i >= 0 {
                addr = addr[..<i]
            }
        }
        if parse_ip(addr) == nil {
            continue
        }
        for a in addrs {
            if a == addr {
                continue 'loop
            }
        }
        addrs = addrs.appending(addr)
    }
    return (addrs, err)
}

function (mutable r: &Resolver).lookup_ip_inner(ctx: context::Context, network: string, host: string) -> ([IPAddr], Error) {
    let mutable addrs: [IPAddr] = nil
    let mutable err: Error = nil
    {
        let (order, conf) = system_conf().host_lookup_order(r, host)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_ip(ctx, network, host, order, conf)
        }
    }
    let mutable lits: [string] = nil
    (lits, err) = r.lookup_host_inner(ctx, host)
    if err != nil {
        return (addrs, err)
    }
    for lit in lits {
        let (host, zone) = split_host_zone(lit)
        {
            let ip = parse_ip(host)
            if ip != nil {
                let addr = IPAddr { ip: ip, zone: zone }
                addrs = addrs.appending(addr)
            }
        }
    }
    return (addrs, err)
}

function (mutable r: &Resolver).lookup_port_inner(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    when network is {
        "ip" => {
            {
                let (p, err) = r.lookup_port_with_network(ctx, "tcp", "ip", service)
                if err == nil {
                    return (p, nil)
                }
            }
            return r.lookup_port_with_network(ctx, "udp", "ip", service)
        }
        "tcp" | "tcp4" | "tcp6" => {
            return r.lookup_port_with_network(ctx, "tcp", "tcp", service)
        }
        "udp" | "udp4" | "udp6" => {
            return r.lookup_port_with_network(ctx, "udp", "udp", service)
        }
        _ => {
            return (0, &DNSError { err: "unknown network", name: network + "/" + service })
        }
    }
}

function (&Resolver).lookup_port_with_network(ctx: context::Context, network: string, err_network: string, service: string) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable lines: [string] = nil
    (lines, err) = query_cs(ctx, network, "127.0.0.1", to_lower(service))
    if err != nil {
        if stringslite::has_suffix(err.error(), "can't translate service") {
            return (0, new_dns_error(err_unknown_port, err_network + "/" + service, ""))
        }
        return (0, new_dns_error(err, err_network + "/" + service, ""))
    }
    if lines.length() == 0 {
        return (0, new_dns_error(err_unknown_port, err_network + "/" + service, ""))
    }
    let f = get_fields(lines[0])
    if f.length() < 2 {
        return (0, new_dns_error(err_unknown_port, err_network + "/" + service, ""))
    }
    let mutable s = f[1]
    {
        let i = bytealg::index_byte_string(s, '!')
        if i >= 0 {
            s = s[i + 1..]
        }
    }
    {
        let (n, _, ok) = dtoi(s)
        if ok {
            return (n, nil)
        }
    }
    return (0, new_dns_error(err_unknown_port, err_network + "/" + service, ""))
}

function (mutable r: &Resolver).lookup_cname_inner(ctx: context::Context, name: string) -> (string, Error) {
    let cname: string = ""
    let mutable err: Error = nil
    {
        let (order, conf) = system_conf().host_lookup_order(r, name)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_cname(ctx, name, order, conf)
        }
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, name, "cname")
    if err != nil {
        if stringslite::has_suffix(err.error(), "dns failure") or stringslite::has_suffix(err.error(), "resource does not exist; negrcode 0") or stringslite::has_suffix(err.error(), "resource does not exist; negrcode") {
            return (abs_domain_name(name), nil)
        }
        return ("", handle_plan9_dns_error(err, cname))
    }
    if lines.length() > 0 {
        {
            let f = get_fields(lines[0])
            if f.length() >= 3 {
                return (f[2] + ".", nil)
            }
        }
    }
    return ("", &DNSError { err: "bad response from ndb/dns", name: name })
}

function (mutable r: &Resolver).lookup_srv_inner(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    let mutable cname: string = ""
    let mutable addrs: [&SRV] = nil
    let mutable err: Error = nil
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_srv(ctx, service, proto, name)
    }
    let mutable target: string = ""
    if service == "" and proto == "" {
        target = name
    } else {
        target = "_" + service + "._" + proto + "." + name
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, target, "srv")
    if err != nil {
        return ("", nil, handle_plan9_dns_error(err, name))
    }
    for line in lines {
        let f = get_fields(line)
        if f.length() < 6 {
            continue
        }
        let (port, _, port_ok) = dtoi(f[4])
        let (priority, _, priority_ok) = dtoi(f[3])
        let (weight, _, weight_ok) = dtoi(f[2])
        if not (port_ok and priority_ok and weight_ok) {
            continue
        }
        addrs = addrs.appending(&SRV { target: abs_domain_name(f[5]), port: port as uint16, priority: priority as uint16, weight: weight as uint16 })
        cname = abs_domain_name(f[0])
    }
    (addrs as ByPriorityWeight).sort()
    return (cname, addrs, err)
}

function (mutable r: &Resolver).lookup_mx_inner(ctx: context::Context, name: string) -> ([&MX], Error) {
    let mutable mx: [&MX] = nil
    let mutable err: Error = nil
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_mx(ctx, name)
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, name, "mx")
    if err != nil {
        return (nil, handle_plan9_dns_error(err, name))
    }
    for line in lines {
        let f = get_fields(line)
        if f.length() < 4 {
            continue
        }
        {
            let (pref, _, ok) = dtoi(f[2])
            if ok {
                mx = mx.appending(&MX { host: abs_domain_name(f[3]), pref: pref as uint16 })
            }
        }
    }
    (mx as ByPref).sort()
    return (mx, err)
}

function (mutable r: &Resolver).lookup_ns_inner(ctx: context::Context, name: string) -> ([&NS], Error) {
    let mutable ns: [&NS] = nil
    let mutable err: Error = nil
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_ns(ctx, name)
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, name, "ns")
    if err != nil {
        return (nil, handle_plan9_dns_error(err, name))
    }
    for line in lines {
        let f = get_fields(line)
        if f.length() < 3 {
            continue
        }
        ns = ns.appending(&NS { host: abs_domain_name(f[2]) })
    }
    return (ns, err)
}

function (mutable r: &Resolver).lookup_txt_inner(ctx: context::Context, name: string) -> ([string], Error) {
    let mutable txt: [string] = nil
    let mutable err: Error = nil
    if system_conf().must_use_go_resolver(r) {
        return r.go_lookup_txt(ctx, name)
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, name, "txt")
    if err != nil {
        return (nil, handle_plan9_dns_error(err, name))
    }
    for line in lines {
        {
            let i = bytealg::index_byte_string(line, '\t')
            if i >= 0 {
                txt = txt.appending(line[i + 1..])
            }
        }
    }
    return (txt, err)
}

function (mutable r: &Resolver).lookup_addr_inner(ctx: context::Context, addr: string) -> ([string], Error) {
    let mutable name: [string] = nil
    let mutable err: Error = nil
    {
        let (order, conf) = system_conf().addr_lookup_order(r, addr)
        if order != HOST_LOOKUP_CGO {
            return r.go_lookup_ptr(ctx, addr, order, conf)
        }
    }
    let mutable arpa: string = ""
    (arpa, err) = reverseaddr(addr)
    if err != nil {
        return (name, err)
    }
    let mutable lines: [string] = nil
    (lines, err) = query_dns(ctx, arpa, "ptr")
    if err != nil {
        return (nil, handle_plan9_dns_error(err, addr))
    }
    for line in lines {
        let f = get_fields(line)
        if f.length() < 3 {
            continue
        }
        name = name.appending(abs_domain_name(f[2]))
    }
    return (name, err)
}

// concurrent_threads_limit returns the number of threads we permit to
// run concurrently doing DNS lookups.
function concurrent_threads_limit() -> integer {
    return 500
}
