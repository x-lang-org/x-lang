// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that Resolver.Dial can be a func returning an in-memory net.Conn
// speaking DNS.

// Translated from go1.27.5 src/net/resolverdialfunc_test.go
module net

import bytes
import context
import errors
import fmt
import reflect
import slices
import testing
import time
import "golang.org/x/net/dns/dnsmessage"

export function test_resolver_dial_func(mutable t: &testing::T) {
    let mutable r = &Resolver { prefer_go: true, dial: new_resolver_dial_func(&ResolverDialHandler {
        start_dial: function(network: string, address: string) -> Error {
            t.logf("StartDial(%q, %q) ...", network, address)
            return nil
        },
        question: function(h: dnsmessage::Header, q: dnsmessage::Question) {
            t.logf("Header: %+v for %q (type=%v, class=%v)", h, q.name.string(), q.type, q.class)
        },
        handle_a: function(w: AWriter, name: string) -> Error {
            w.add_ip(([byte; 4]) { 1, 2, 3, 4 })
            w.add_ip(([byte; 4]) { 5, 6, 7, 8 })
            return nil
        },
        handle_aaaa: function(w: AAAAWriter, name: string) -> Error {
            w.add_ip(([byte; 16]) { 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 15 })
            w.add_ip(([byte; 16]) { 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 14, 0 })
            return nil
        },
        handle_srv: function(w: SRVWriter, name: string) -> Error {
            w.add_srv(1, 2, 80, "foo.bar.")
            w.add_srv(2, 3, 81, "bar.baz.")
            return nil
        },
    }) }
    let ctx = context::background()
    const FAKE_DOMAIN = "something-that-is-a-not-a-real-domain.fake-tld."
    t.run("LookupIP", function(mutable t: &testing::T) {
        let (ips, err) = r.lookup_ip(ctx, "ip", FAKE_DOMAIN)
        if err != nil {
            t.fatal(err)
        }
        {
            let got = sorted_ip_strings(ips)
            let want = ["0:200::e00", "1.2.3.4", "1::f", "5.6.7.8"]
            if not slices::equal(got, want) {
                t.errorf("LookupIP wrong.\n got: %q\nwant: %q\n", got, want)
            }
        }
    })
    t.run("LookupSRV", function(mutable t: &testing::T) {
        let (_, got, err) = r.lookup_srv(ctx, "some-service", "tcp", FAKE_DOMAIN)
        if err != nil {
            t.fatal(err)
        }
        let want: [&SRV] = [&SRV { target: "foo.bar.", port: 80, priority: 1, weight: 2 }, &SRV { target: "bar.baz.", port: 81, priority: 2, weight: 3 }]
        if not reflect::deep_equal(got, want) {
            t.errorf("wrong result. got:")
            for r in got {
                t.logf("  - %+v", r)
            }
        }
    })
}

function sorted_ip_strings(ips: [IP]) -> [string] {
    let mutable ret = ([string])::with_length(ips.length())
    for (i, ip) in ips {
        ret[i] = ip.string()
    }
    slices::sort(ret)
    return ret
}

function new_resolver_dial_func(h: &ResolverDialHandler) -> (context::Context, string, string) -> (Conn, Error) {
    return function(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
        let a = &ResolverFuncConn { h: h, network: network, address: address, ttl: 10 }
        if h.start_dial != nil {
            {
                let err = h.start_dial(network, address)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        return (a, nil)
    }
}

struct ResolverDialHandler {
    export start_dial: (string, string) -> Error,
    export question: (dnsmessage::Header, dnsmessage::Question) -> unit,
    export handle_a: (AWriter, string) -> Error,
    export handle_aaaa: (AAAAWriter, string) -> Error,
    export handle_srv: (SRVWriter, string) -> Error,
}

export struct ResponseWriter {
    a: &ResolverFuncConn,
}

function (w: ResponseWriter).header() -> dnsmessage::ResourceHeader {
    let q = w.a.q
    return dnsmessage::ResourceHeader { name: q.name, type: q.type, class: q.class, ttl: w.a.ttl }
}

// ResponseWriter.set_ttl sets the TTL for subsequent written resources.
// Once a resource has been written, SetTTL calls are no-ops.
// That is, it can only be called at most once, before anything
// else is written.
export function (mutable w: ResponseWriter).set_ttl(seconds: uint32) {
    if w.a.wrote {
        return
    }
    w.a.ttl = seconds
}

export struct AWriter {
    export response_writer: ResponseWriter,
}

export function (self_recv: AWriter).set_ttl(seconds: uint32) {
    self_recv.response_writer.set_ttl(seconds)
}

function (self_recv: AWriter).header() -> dnsmessage::ResourceHeader {
    return self_recv.response_writer.header()
}

export function (mutable w: AWriter).add_ip(v4: [byte; 4]) {
    w.response_writer.a.wrote = true
    let err = w.response_writer.a.builder.a_resource(w.response_writer.header(), dnsmessage::AResource { a: v4 })
    if err != nil {
        panic(err)
    }
}

export struct AAAAWriter {
    export response_writer: ResponseWriter,
}

export function (self_recv: AAAAWriter).set_ttl(seconds: uint32) {
    self_recv.response_writer.set_ttl(seconds)
}

function (self_recv: AAAAWriter).header() -> dnsmessage::ResourceHeader {
    return self_recv.response_writer.header()
}

export function (mutable w: AAAAWriter).add_ip(v6: [byte; 16]) {
    w.response_writer.a.wrote = true
    let err = w.response_writer.a.builder.aaaa_resource(w.response_writer.header(), dnsmessage::AAAAResource { aaaa: v6 })
    if err != nil {
        panic(err)
    }
}

export struct SRVWriter {
    export response_writer: ResponseWriter,
}

export function (self_recv: SRVWriter).set_ttl(seconds: uint32) {
    self_recv.response_writer.set_ttl(seconds)
}

function (self_recv: SRVWriter).header() -> dnsmessage::ResourceHeader {
    return self_recv.response_writer.header()
}

// SRVWriter.add_srv adds a SRV record. The target name must end in a period and
// be 63 bytes or fewer.
export function (mutable w: SRVWriter).add_srv(priority: uint16, weight: uint16, port: uint16, target: string) -> Error {
    let (target_name, mutable err) = dnsmessage::new_name(target)
    if err != nil {
        return err
    }
    w.response_writer.a.wrote = true
    err = w.response_writer.a.builder.srv_resource(w.response_writer.header(), dnsmessage::SRVResource { priority: priority, weight: weight, port: port, target: target_name })
    if err != nil {
        panic(err)
    }
    return nil
}

export let err_not_exist = errors::new("name does not exist")

export let err_refused = errors::new("refused")

struct ResolverFuncConn {
    h: &ResolverDialHandler,
    network: string,
    address: string,
    builder: &dnsmessage::Builder,
    q: dnsmessage::Question,
    ttl: uint32,
    wrote: boolean,
    rbuf: bytes::Buffer,
}

export function (&ResolverFuncConn).close() -> Error {
    return nil
}

export function (&ResolverFuncConn).local_addr() -> Addr {
    return Someaddr {}
}

export function (&ResolverFuncConn).remote_addr() -> Addr {
    return Someaddr {}
}

export function (&ResolverFuncConn).set_deadline(t: time::Time) -> Error {
    return nil
}

export function (&ResolverFuncConn).set_read_deadline(t: time::Time) -> Error {
    return nil
}

export function (&ResolverFuncConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

export function (mutable a: &ResolverFuncConn).read(p: [byte]) -> (integer, Error) {
    return a.rbuf.read(p)
}

export function (mutable a: &ResolverFuncConn).write(packet: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if packet.length() < 2 {
        return (0, fmt::errorf("short write of %d bytes; want 2+", packet.length()))
    }
    let req_len = ((packet[0] as integer) << 8) | (packet[1] as integer)
    let req = packet[2..]
    if req.length() != req_len {
        return (0, fmt::errorf("packet declared length %d doesn't match body length %d", req_len, req.length()))
    }
    let mutable parser = dnsmessage::Parser {}
    let mutable h = dnsmessage::Header {}
    (h, err) = parser.start(req)
    if err != nil {
        return (0, err)
    }
    let mutable q = dnsmessage::Question {}
    (q, err) = parser.question()
    let had_q = err == nil
    if err == nil and a.h.question != nil {
        a.h.question(h, q)
    }
    if err != nil and err != dnsmessage::err_section_done {
        return (0, err)
    }
    let mutable resh = h
    resh.response = true
    resh.authoritative = true
    if had_q {
        resh.r_code = dnsmessage::R_CODE_SUCCESS
    } else {
        resh.r_code = dnsmessage::R_CODE_NOT_IMPLEMENTED
    }
    a.rbuf.grow(514)
    a.rbuf.write_byte('X')
    a.rbuf.write_byte('Y')
    let mutable builder = dnsmessage::new_builder(a.rbuf.bytes(), resh)
    a.builder = &builder
    if had_q {
        a.q = q
        a.builder.start_questions()
        let err = a.builder.question(q)
        if err != nil {
            return (0, fmt::errorf("Question: %w", err))
        }
        a.builder.start_answers()
        when q.type is {
            dnsmessage::TYPE_A => {
                if a.h.handle_a != nil {
                    resh.r_code = map_r_code(a.h.handle_a(AWriter { response_writer: ResponseWriter { a: a } }, q.name.string()))
                }
            }
            dnsmessage::TYPE_AAAA => {
                if a.h.handle_aaaa != nil {
                    resh.r_code = map_r_code(a.h.handle_aaaa(AAAAWriter { response_writer: ResponseWriter { a: a } }, q.name.string()))
                }
            }
            dnsmessage::TYPE_SRV => {
                if a.h.handle_srv != nil {
                    resh.r_code = map_r_code(a.h.handle_srv(SRVWriter { response_writer: ResponseWriter { a: a } }, q.name.string()))
                }
            }
        }
    }
    let mutable tcp_res: [byte] = nil
    (tcp_res, err) = builder.finish()
    if err != nil {
        return (0, fmt::errorf("Finish: %w", err))
    }
    n = tcp_res.length() - 2
    tcp_res[0] = (n >> 8) as byte
    tcp_res[1] = n as byte
    a.rbuf.write(tcp_res[2..])
    return (packet.length(), nil)
}

struct Someaddr {}

export function (Someaddr).network() -> string {
    return "unused"
}

export function (Someaddr).string() -> string {
    return "unused-someaddr"
}

function map_r_code(err: Error) -> dnsmessage::RCode {
    when err is {
        nil => {
            return dnsmessage::R_CODE_SUCCESS
        }
        err_not_exist => {
            return dnsmessage::R_CODE_NAME_ERROR
        }
        err_refused => {
            return dnsmessage::R_CODE_REFUSED
        }
        _ => {
            return dnsmessage::R_CODE_SERVER_FAILURE
        }
    }
}
