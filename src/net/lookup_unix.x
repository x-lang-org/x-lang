// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1

// Translated from go1.27.5 src/net/lookup_unix.go
module net

import context
import internal.bytealg
import sync

// read_protocols_once loads contents of /etc/protocols into protocols map
// for quick access.
let read_protocols_once = sync::once_func(function() {
    let (mutable file, err) = open("/etc/protocols")
    if err != nil {
        return
    }
    defer file.close()
    {
        let (mutable line, mutable ok) = file.read_line()
        while ok {
            {
                let i = bytealg::index_byte_string(line, '#')
                if i >= 0 {
                    line = line[0..<i]
                }
            }
            let f = get_fields(line)
            if f.length() < 2 {
                (line, ok) = file.read_line()
                continue
            }
            {
                let (proto, _, ok) = dtoi(f[1])
                if ok {
                    {
                        let (_, ok) = protocols[f[0]]
                        if not ok {
                            protocols[f[0]] = proto
                        }
                    }
                    for alias in f[2..] {
                        {
                            let (_, ok) = protocols[alias]
                            if not ok {
                                protocols[alias] = proto
                            }
                        }
                    }
                }
            }
            (line, ok) = file.read_line()
        }
    }
})

// lookup_protocol looks up IP protocol name in /etc/protocols and
// returns correspondent protocol number.
function lookup_protocol(_: context::Context, name: string) -> (integer, Error) {
    read_protocols_once()
    return lookup_protocol_map(name)
}

function (mutable r: &Resolver).lookup_host_inner(ctx: context::Context, host: string) -> ([string], Error) {
    let (order, conf) = system_conf().host_lookup_order(r, host)
    if order == HOST_LOOKUP_CGO {
        return cgo_lookup_host(ctx, host)
    }
    return r.go_lookup_host_order(ctx, host, order, conf)
}

function (mutable r: &Resolver).lookup_ip_inner(ctx: context::Context, network: string, host: string) -> ([IPAddr], Error) {
    let mutable err: Error = nil
    let (order, conf) = system_conf().host_lookup_order(r, host)
    if order == HOST_LOOKUP_CGO {
        return cgo_lookup_ip(ctx, network, host)
    }
    let mutable ips: [IPAddr] = nil
    (ips, _, err) = r.go_lookup_ipcname_order(ctx, network, host, order, conf)
    return (ips, err)
}

function (r: &Resolver).lookup_port_inner(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    if not system_conf().must_use_go_resolver(r) {
        let (port, err) = cgo_lookup_port(ctx, network, service)
        if err != nil {
            {
                let (port, err) = go_lookup_port(network, service)
                if err == nil {
                    return (port, nil)
                }
            }
        }
        return (port, err)
    }
    return go_lookup_port(network, service)
}

function (mutable r: &Resolver).lookup_cname_inner(ctx: context::Context, name: string) -> (string, Error) {
    let (order, conf) = system_conf().host_lookup_order(r, name)
    if order == HOST_LOOKUP_CGO {
        {
            let (cname, err) = cgo_lookup_cname(ctx, name)
            if err == nil {
                return (cname, nil)
            }
        }
    }
    return r.go_lookup_cname(ctx, name, order, conf)
}

function (mutable r: &Resolver).lookup_srv_inner(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    return r.go_lookup_srv(ctx, service, proto, name)
}

function (mutable r: &Resolver).lookup_mx_inner(ctx: context::Context, name: string) -> ([&MX], Error) {
    return r.go_lookup_mx(ctx, name)
}

function (mutable r: &Resolver).lookup_ns_inner(ctx: context::Context, name: string) -> ([&NS], Error) {
    return r.go_lookup_ns(ctx, name)
}

function (mutable r: &Resolver).lookup_txt_inner(ctx: context::Context, name: string) -> ([string], Error) {
    return r.go_lookup_txt(ctx, name)
}

function (mutable r: &Resolver).lookup_addr_inner(ctx: context::Context, addr: string) -> ([string], Error) {
    let (order, conf) = system_conf().addr_lookup_order(r, addr)
    if order == HOST_LOOKUP_CGO {
        return cgo_lookup_ptr(ctx, addr)
    }
    return r.go_lookup_ptr(ctx, addr, order, conf)
}
