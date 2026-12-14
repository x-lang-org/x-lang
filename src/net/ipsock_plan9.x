// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/ipsock_plan9.go
module net

import context
import internal.bytealg
import internal.strconv
import io.fs
import os
import syscall

// IpStackCapabilities.probe probes IPv4, IPv6 and IPv4-mapped IPv6 communication
// capabilities.
// Plan 9 uses IPv6 natively, see ip(3).
function (mutable p: &IpStackCapabilities).probe() {
    p.ipv4_enabled = probe(netdir + "/iproute", "4i")
    p.ipv6_enabled = probe(netdir + "/iproute", "6i")
    if p.ipv4_enabled and p.ipv6_enabled {
        p.ipv4_mapped_i_pv6_enabled = true
    }
}

function probe(filename: string, query: string) -> boolean {
    let mutable file: &File = nil
    let mutable err: Error = nil
    {
        (file, err) = open(filename)
        if err != nil {
            return false
        }
    }
    defer file.close()
    let mutable r = false
    {
        let (mutable line, mutable ok) = file.read_line()
        while ok and not r {
            let f = get_fields(line)
            if f.length() < 3 {
                (line, ok) = file.read_line()
                continue
            }
            {
                let mutable i = 0
                while i < f.length() {
                    if query == f[i] {
                        r = true
                        break
                    }
                    i += 1
                }
            }
            (line, ok) = file.read_line()
        }
    }
    return r
}

// parse_plan9_addr parses address of the form [ip!]port (e.g. 127.0.0.1!80).
function parse_plan9_addr(s: string) -> (IP, integer, Error) {
    let mutable addr = i_pv4zero
    let i = bytealg::index_byte_string(s, '!')
    if i >= 0 {
        addr = parse_ip(s[..<i])
        if addr == nil {
            return (nil, 0, &ParseError { type: "IP address", text: s })
        }
    }
    let (p, plen, ok) = dtoi(s[i + 1..])
    if not ok {
        return (nil, 0, &ParseError { type: "port", text: s })
    }
    if p < 0 or p > 0xFFFF {
        return (nil, 0, &AddrError { err: "invalid port", addr: s[i + 1..<i + 1 + plen] })
    }
    return (addr, p, nil)
}

function read_plan9_addr(net: string, filename: string) -> (Addr, Error) {
    let mutable addr: Addr = nil
    let mutable err: Error = nil
    let buf: [byte; 128] = ([byte; 128])::zero()
    let mutable f: &os::File = nil
    (f, err) = os::open(filename)
    if err != nil {
        return (addr, err)
    }
    defer f.close()
    let mutable n: integer = 0
    (n, err) = f.read(buf[..])
    if err != nil {
        return (addr, err)
    }
    let mutable ip: IP = nil
    let mutable port: integer = 0
    (ip, port, err) = parse_plan9_addr(buf[..<n] as string)
    if err != nil {
        return (addr, err)
    }
    when net is {
        "tcp4" | "udp4" => {
            if ip.equal(i_pv6zero) {
                ip = ip[..<I_PV4LEN]
            }
        }
    }
    when net is {
        "tcp" | "tcp4" | "tcp6" => {
            addr = &TCPAddr { ip: ip, port: port }
        }
        "udp" | "udp4" | "udp6" => {
            addr = &UDPAddr { ip: ip, port: port }
        }
        _ => {
            return (nil, net as UnknownNetworkError)
        }
    }
    return (addr, nil)
}

function start_plan9(ctx: context::Context, net: string, addr: Addr) -> (&os::File, string, string, string, Error) {
    let ctl: &os::File = nil
    let mutable dest: string = ""
    let mutable proto: string = ""
    let name: string = ""
    let mutable err: Error = nil
    let mutable ip: IP = nil
    let mutable port: integer = 0
    when addr is {
        &TCPAddr as a => {
            proto = "tcp"
            ip = a.ip
            port = a.port
        }
        &UDPAddr as a => {
            proto = "udp"
            ip = a.ip
            port = a.port
        }
        _ => {
            err = net as UnknownNetworkError
            return (ctl, dest, proto, name, err)
        }
    }
    if port > 65535 {
        err = "port should be < 65536" as InvalidAddrError
        return (ctl, dest, proto, name, err)
    }
    let mutable clone: string = ""
    (clone, dest, err) = query_cs1(ctx, proto, ip, port)
    if err != nil {
        err = handle_plan9_dns_error(err, net + ":" + ip.string() + ":" + strconv::itoa(port))
        return (ctl, dest, proto, name, err)
    }
    let mutable f: &os::File = nil
    (f, err) = os::open_file(clone, os::O_RDWR, 0)
    if err != nil {
        return (ctl, dest, proto, name, err)
    }
    let buf: [byte; 16] = ([byte; 16])::zero()
    let mutable n: integer = 0
    (n, err) = f.read(buf[..])
    if err != nil {
        f.close()
        return (ctl, dest, proto, name, err)
    }
    return (f, dest, proto, buf[..<n] as string, nil)
}

function fix_err(err: Error) {
    let (mutable oe, ok) = try_as<&OpError>(err)
    if not ok {
        return
    }
    let non_nil_interface = function(a: Addr) -> boolean {
        when a is {
            &TCPAddr as a => {
                return a == nil
            }
            &UDPAddr as a => {
                return a == nil
            }
            &IPAddr as a => {
                return a == nil
            }
            _ => {
                return false
            }
        }
    }
    if non_nil_interface(oe.source) {
        oe.source = nil
    }
    if non_nil_interface(oe.addr) {
        oe.addr = nil
    }
    {
        let (pe, mutable ok) = try_as<&fs::PathError>(oe.err)
        if ok {
            {
                (_, ok) = try_as<syscall::ErrorString>(pe.err)
                if ok {
                    oe.err = pe.err
                }
            }
        }
    }
}

function dial_plan9(ctx: context::Context, net: string, laddr: Addr, raddr: Addr) -> (&NetFD, Error) {
    let err: Error = nil
    defer function() {
        fix_err(err)
    }()
    struct Res {
        fd: &NetFD,
        err: Error,
    }
    let resc = Channel<Res>::new()
    concurrently { function() {
        let (mutable fd, err) = dial_plan9_blocking(ctx, net, laddr, raddr)
        wait race {
            resc.send(Res { fd: fd, err: err }) => {
            }
            ctx.done().receive() => {
                if fd != nil {
                    fd.close()
                }
            }
        }
    }() }
    wait race {
        let res = resc.receive() => {
            return (res.fd, res.err)
        }
        ctx.done().receive() => {
            return (nil, map_err(ctx.err()))
        }
    }
}

function dial_plan9_blocking(ctx: context::Context, net: string, mutable laddr: Addr, mutable raddr: Addr) -> (&NetFD, Error) {
    let mutable err: Error = nil
    if is_wildcard(raddr) {
        raddr = to_local(raddr, net)
    }
    let mutable f: &os::File = nil
    let mutable dest: string = ""
    let mutable proto: string = ""
    let mutable name: string = ""
    (f, dest, proto, name, err) = start_plan9(ctx, net, raddr)
    if err != nil {
        return (nil, err)
    }
    {
        let la = plan9_local_addr(laddr)
        if la == "" {
            err = hangup_ctl_write(ctx, proto, f, "connect " + dest)
        } else {
            err = hangup_ctl_write(ctx, proto, f, "connect " + dest + " " + la)
        }
    }
    if err != nil {
        f.close()
        return (nil, err)
    }
    let mutable data: &os::File = nil
    (data, err) = os::open_file(netdir + "/" + proto + "/" + name + "/data", os::O_RDWR, 0)
    if err != nil {
        f.close()
        return (nil, err)
    }
    (laddr, err) = read_plan9_addr(net, netdir + "/" + proto + "/" + name + "/local")
    if err != nil {
        data.close()
        f.close()
        return (nil, err)
    }
    return (new_fd(proto, name, nil, f, data, laddr, raddr), nil)
}

function listen_plan9(ctx: context::Context, net: string, mutable laddr: Addr) -> (&NetFD, Error) {
    let mutable err: Error = nil
    defer function() {
        fix_err(err)
    }()
    let mutable f: &os::File = nil
    let mutable dest: string = ""
    let mutable proto: string = ""
    let mutable name: string = ""
    (f, dest, proto, name, err) = start_plan9(ctx, net, laddr)
    if err != nil {
        return (nil, err)
    }
    (_, err) = f.write_string("announce " + dest)
    if err != nil {
        f.close()
        return (nil, &OpError { op: "announce", net: net, source: laddr, addr: nil, err: err })
    }
    (laddr, err) = read_plan9_addr(net, netdir + "/" + proto + "/" + name + "/local")
    if err != nil {
        f.close()
        return (nil, err)
    }
    return (new_fd(proto, name, nil, f, nil, laddr, nil), nil)
}

function (fd: &NetFD).net_fd() -> &NetFD {
    return new_fd(fd.net, fd.n, fd.listen, fd.ctl, fd.data, fd.laddr, fd.raddr)
}

function (mutable fd: &NetFD).accept_plan9() -> (&NetFD, Error) {
    let mutable err: Error = nil
    defer function() {
        fix_err(err)
    }()
    {
        let err = fd.pfd.read_lock()
        if err != nil {
            return (nil, err)
        }
    }
    defer fd.pfd.read_unlock()
    let mutable listen: &os::File = nil
    (listen, err) = os::open(fd.dir + "/listen")
    if err != nil {
        return (nil, err)
    }
    let buf: [byte; 16] = ([byte; 16])::zero()
    let mutable n: integer = 0
    (n, err) = listen.read(buf[..])
    if err != nil {
        listen.close()
        return (nil, err)
    }
    let name = buf[..<n] as string
    let mutable ctl: &os::File = nil
    (ctl, err) = os::open_file(netdir + "/" + fd.net + "/" + name + "/ctl", os::O_RDWR, 0)
    if err != nil {
        listen.close()
        return (nil, err)
    }
    let mutable data: &os::File = nil
    (data, err) = os::open_file(netdir + "/" + fd.net + "/" + name + "/data", os::O_RDWR, 0)
    if err != nil {
        listen.close()
        ctl.close()
        return (nil, err)
    }
    let mutable raddr: Addr = nil
    (raddr, err) = read_plan9_addr(fd.net, netdir + "/" + fd.net + "/" + name + "/remote")
    if err != nil {
        listen.close()
        ctl.close()
        data.close()
        return (nil, err)
    }
    return (new_fd(fd.net, name, listen, ctl, data, fd.laddr, raddr), nil)
}

function is_wildcard(a: Addr) -> boolean {
    let mutable wildcard: boolean = false
    when a is {
        &TCPAddr as a => {
            wildcard = a.is_wildcard()
        }
        &UDPAddr as a => {
            wildcard = a.is_wildcard()
        }
        &IPAddr as a => {
            wildcard = a.is_wildcard()
        }
    }
    return wildcard
}

function to_local(a: Addr, net: string) -> Addr {
    when a is {
        &TCPAddr as a => {
            a.ip = loopback_ip(net)
        }
        &UDPAddr as a => {
            a.ip = loopback_ip(net)
        }
        &IPAddr as a => {
            a.ip = loopback_ip(net)
        }
    }
    return a
}

// plan9_local_addr returns a Plan 9 local address string.
// See setladdrport at https://9p.io/sources/plan9/sys/src/9/ip/devip.c.
function plan9_local_addr(addr: Addr) -> string {
    let mutable ip: IP = nil
    let mutable port = 0
    when addr is {
        &TCPAddr as a => {
            if a != nil {
                ip = a.ip
                port = a.port
            }
        }
        &UDPAddr as a => {
            if a != nil {
                ip = a.ip
                port = a.port
            }
        }
    }
    if ip.length() == 0 or ip.is_unspecified() {
        if port == 0 {
            return ""
        }
        return strconv::itoa(port)
    }
    return ip.string() + "!" + strconv::itoa(port)
}

function hangup_ctl_write(ctx: context::Context, proto: string, mutable ctl: &os::File, msg: string) -> Error {
    if proto != "tcp" {
        let (_, err) = ctl.write_string(msg)
        return err
    }
    let written = Channel<struct {}>::new()
    let errc = Channel<Error>::new()
    concurrently { function() {
        wait race {
            ctx.done().receive() => {
                ctl.write_string("hangup")
                errc.send(map_err(ctx.err()))
            }
            written.receive() => {
                errc.send(nil)
            }
        }
    }() }
    let (_, err) = ctl.write_string(msg)
    written.close()
    {
        let e = errc.receive()
        if err == nil and e != nil {
            return e
        }
    }
    return err
}
