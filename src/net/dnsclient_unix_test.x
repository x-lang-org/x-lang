// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/dnsclient_unix_test.go
module net

import context
import errors
import fmt
import maps
import os
import path
import path.filepath
import reflect
import runtime
import slices
import strings
import sync
import sync.atomic
import testing
import time
import "golang.org/x/net/dns/dnsmessage"

// Test address from 192.0.2.0/24 block, reserved by RFC 5737 for documentation.
export let test_addr: [byte; 4] = [0xc0, 0x00, 0x02, 0x01]

// Test address from 2001:db8::/32 block, reserved by RFC 3849 for documentation.
export let test_addr6: [byte; 16] = [0x20, 0x01, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]

function must_new_name(name: string) -> dnsmessage::Name {
    let (nn, err) = dnsmessage::new_name(name)
    if err != nil {
        panic(fmt::sprint("creating name: ", err))
    }
    return nn
}

function must_question(name: string, qtype: dnsmessage::Type, class_val: dnsmessage::Class) -> dnsmessage::Question {
    return dnsmessage::Question { name: must_new_name(name), type: qtype, class: class_val }
}

let dns_transport_fallback_tests: [struct { server: string, question: dnsmessage::Question, timeout: integer, rcode: dnsmessage::RCode }] = [struct { server: string, question: dnsmessage::Question, timeout: integer, rcode: dnsmessage::RCode } {
    server: "8.8.8.8:53",
    question: must_question("com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET),
    timeout: 2,
    rcode: dnsmessage::R_CODE_SUCCESS,
}, struct { server: string, question: dnsmessage::Question, timeout: integer, rcode: dnsmessage::RCode } {
    server: "8.8.4.4:53",
    question: must_question("com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET),
    timeout: 4,
    rcode: dnsmessage::R_CODE_SUCCESS,
}]

export function test_dns_transport_fallback(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions }
        if n == "udp" {
            r.header.truncated = true
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    for tt in dns_transport_fallback_tests {
        let (ctx, cancel) = context::with_cancel(context::background())
        defer cancel()
        let (_, h, err) = r.exchange(ctx, tt.server, tt.question, time::SECOND, USE_UDP_OR_TCP, false)
        if err != nil {
            t.common.error(err)
            continue
        }
        if h.r_code != tt.rcode {
            t.common.errorf("got %v from %v; want %v", h.r_code, tt.server, tt.rcode)
            continue
        }
    }
}

export function test_dns_transport_no_fallback_on_tcp(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS, truncated: true }, questions: q.questions }
        if n == "tcp" {
            r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                name: q.questions[0].name,
                type: dnsmessage::TYPE_A,
                class: dnsmessage::CLASS_INET,
                length: 4,
            }, body: &dnsmessage::AResource { a: test_addr } }]
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    for tt in dns_transport_fallback_tests {
        let (ctx, cancel) = context::with_cancel(context::background())
        defer cancel()
        let (mutable p, h, mutable err) = r.exchange(ctx, tt.server, tt.question, time::SECOND, USE_UDP_OR_TCP, false)
        if err != nil {
            t.common.error(err)
            continue
        }
        if h.r_code != tt.rcode {
            t.common.errorf("got %v from %v; want %v", h.r_code, tt.server, tt.rcode)
            continue
        }
        let mutable a: [dnsmessage::Resource] = nil
        (a, err) = p.all_answers()
        if err != nil {
            t.common.errorf("unexpected error %v getting all answers from %v", err, tt.server)
            continue
        }
        if a.length() != 1 {
            t.common.errorf("got %d answers from %v; want 1", a.length(), tt.server)
            continue
        }
    }
}

// See RFC 6761 for further information about the reserved, pseudo
// domain names.
let special_domain_name_tests: [struct { question: dnsmessage::Question, rcode: dnsmessage::RCode }] = [
    struct { question: dnsmessage::Question, rcode: dnsmessage::RCode } { question: must_question("1.0.168.192.in-addr.arpa.", dnsmessage::TYPE_PTR, dnsmessage::CLASS_INET), rcode: dnsmessage::R_CODE_NAME_ERROR },
    struct { question: dnsmessage::Question, rcode: dnsmessage::RCode } { question: must_question("test.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), rcode: dnsmessage::R_CODE_NAME_ERROR },
    struct { question: dnsmessage::Question, rcode: dnsmessage::RCode } { question: must_question("example.com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), rcode: dnsmessage::R_CODE_SUCCESS },
    struct { question: dnsmessage::Question, rcode: dnsmessage::RCode } { question: must_question("localhost.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), rcode: dnsmessage::R_CODE_NAME_ERROR },
    struct { question: dnsmessage::Question, rcode: dnsmessage::RCode } { question: must_question("invalid.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), rcode: dnsmessage::R_CODE_NAME_ERROR }
]

export function test_special_domain_name(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        when q.questions[0].name.string() is {
            "example.com." => {
                r.header.r_code = dnsmessage::R_CODE_SUCCESS
            }
            _ => {
                r.header.r_code = dnsmessage::R_CODE_NAME_ERROR
            }
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let server = "8.8.8.8:53"
    for tt in special_domain_name_tests {
        let (ctx, cancel) = context::with_cancel(context::background())
        defer cancel()
        let (_, h, err) = r.exchange(ctx, server, tt.question, 3 * time::SECOND, USE_UDP_OR_TCP, false)
        if err != nil {
            t.common.error(err)
            continue
        }
        if h.r_code != tt.rcode {
            t.common.errorf("got %v from %v; want %v", h.r_code, server, tt.rcode)
            continue
        }
    }
}

// Issue 13705: don't try to resolve onion addresses, etc
export function test_avoid_dns_name(mutable t: &testing::T) {
    let tests: [struct { name: string, avoid: boolean }] = [
        struct { name: string, avoid: boolean } { name: "foo.com", avoid: false },
        struct { name: string, avoid: boolean } { name: "foo.com.", avoid: false },
        struct { name: string, avoid: boolean } { name: "foo.onion.", avoid: true },
        struct { name: string, avoid: boolean } { name: "foo.onion", avoid: true },
        struct { name: string, avoid: boolean } { name: "foo.ONION", avoid: true },
        struct { name: string, avoid: boolean } { name: "foo.ONION.", avoid: true },
        struct { name: string, avoid: boolean } { name: "foo.local.", avoid: false },
        struct { name: string, avoid: boolean } { name: "foo.local", avoid: false },
        struct { name: string, avoid: boolean } { name: "foo.LOCAL", avoid: false },
        struct { name: string, avoid: boolean } { name: "foo.LOCAL.", avoid: false },
        struct { name: string, avoid: boolean } { name: "", avoid: true },
        struct { name: string, avoid: boolean } { name: "local", avoid: false },
        struct { name: string, avoid: boolean } { name: "onion", avoid: false },
        struct { name: string, avoid: boolean } { name: "local.", avoid: false },
        struct { name: string, avoid: boolean } { name: "onion.", avoid: false }
    ]
    for tt in tests {
        let got = avoid_dns(tt.name)
        if got != tt.avoid {
            t.common.errorf("avoidDNS(%q) = %v; want %v", tt.name, got, tt.avoid)
        }
    }
}

export function test_name_list_avoid_dns(mutable t: &testing::T) {
    let mutable c = &DnsConfig { search: ["go.dev.", "onion."] }
    let mutable got = c.name_list("www")
    if not slices::equal(got, ["www.", "www.go.dev."]) {
        t.common.fatalf("nameList(\"www\") = %v, want \"www.\", \"www.go.dev.\"", got)
    }
    got = c.name_list("www.onion")
    if not slices::equal(got, ["www.onion.go.dev."]) {
        t.common.fatalf("nameList(\"www.onion\") = %v, want \"www.onion.go.dev.\"", got)
    }
}

let mutable fake_dns_server_successful = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
    let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
    if q.questions.length() == 1 and q.questions[0].type == dnsmessage::TYPE_A {
        r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
            name: q.questions[0].name,
            type: dnsmessage::TYPE_A,
            class: dnsmessage::CLASS_INET,
            length: 4,
        }, body: &dnsmessage::AResource { a: test_addr } }]
    }
    return (r, nil)
} }

// Issue 13705: don't try to resolve onion addresses, etc
export function test_lookup_tor_onion(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let mutable r = Resolver { prefer_go: true, dial: fake_dns_server_successful.dial_context }
    let (addrs, err) = r.lookup_ip_addr(context::background(), "foo.onion.")
    if err != nil {
        t.common.fatalf("lookup = %v; want nil", err)
    }
    if addrs.length() > 0 {
        t.common.errorf("unexpected addresses: %v", addrs)
    }
}

struct ResolvConfTest {
    dir: string,
    path: string,
    resolver_config: &ResolverConfig,
}

function (self_recv: ResolvConfTest).init() {
    self_recv.resolver_config.init()
}

function (self_recv: ResolvConfTest).release_sema() {
    self_recv.resolver_config.release_sema()
}

function (self_recv: ResolvConfTest).try_acquire_sema() -> boolean {
    return self_recv.resolver_config.try_acquire_sema()
}

function (self_recv: ResolvConfTest).try_update(name: string) {
    self_recv.resolver_config.try_update(name)
}

function new_resolv_conf_test() -> (&ResolvConfTest, Error) {
    let (dir, err) = os::mkdir_temp("", "go-resolvconftest")
    if err != nil {
        return (nil, err)
    }
    let mutable conf = &ResolvConfTest { dir: dir, path: path::join(dir, "resolv.conf"), resolver_config: &resolv_conf }
    conf.resolver_config.init_once.do(conf.resolver_config.init)
    return (conf, nil)
}

function (conf: &ResolvConfTest).write(lines: [string]) -> Error {
    let (mutable f, err) = os::open_file(conf.path, os::O_CREATE | os::O_TRUNC | os::O_WRONLY, 0o600)
    if err != nil {
        return err
    }
    {
        let (_, err) = f.write_string(strings::join(lines, "\n"))
        if err != nil {
            f.close()
            return err
        }
    }
    f.close()
    return nil
}

function (mutable conf: &ResolvConfTest).write_and_update(lines: [string]) -> Error {
    return conf.write_and_update_with_last_checked_time(lines, distant_future)
}

function (mutable conf: &ResolvConfTest).write_and_update_with_last_checked_time(lines: [string], last_checked: time::Time) -> Error {
    {
        let err = conf.write(lines)
        if err != nil {
            return err
        }
    }
    return conf.force_update(conf.path, last_checked)
}

function (mutable conf: &ResolvConfTest).force_update(name: string, last_checked: time::Time) -> Error {
    let dns_conf = dns_read_config(name)
    if not conf.force_update_conf(dns_conf, last_checked) {
        return fmt::errorf("tryAcquireSema for %s failed", name)
    }
    return nil
}

function (mutable conf: &ResolvConfTest).force_update_conf(c: &DnsConfig, last_checked: time::Time) -> boolean {
    conf.resolver_config.dns_config.store(c)
    {
        let mutable i = 0
        while i < 5 {
            if conf.resolver_config.try_acquire_sema() {
                conf.resolver_config.last_checked = last_checked
                conf.resolver_config.release_sema()
                return true
            }
            i += 1
        }
    }
    return false
}

function (mutable conf: &ResolvConfTest).servers() -> [string] {
    return conf.resolver_config.dns_config.load().servers
}

function (mutable conf: &ResolvConfTest).teardown() -> Error {
    let err = conf.force_update("/etc/resolv.conf", time::Time {})
    os::remove_all(conf.dir)
    return err
}

let update_resolv_conf_tests: [struct { name: string, lines: [string], servers: [string] }] = [struct { name: string, lines: [string], servers: [string] } { name: "golang.org", lines: ["nameserver 8.8.8.8"], servers: ["8.8.8.8:53"] }, struct { name: string, lines: [string], servers: [string] } { name: "", lines: nil, servers: default_ns }, struct { name: string, lines: [string], servers: [string] } { name: "www.example.com", lines: ["nameserver 8.8.4.4"], servers: ["8.8.4.4:53"] }]

export function test_update_resolv_conf(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let mutable r = Resolver { prefer_go: true, dial: fake_dns_server_successful.dial_context }
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    for (i, tt) in update_resolv_conf_tests {
        {
            let err = conf.write_and_update(tt.lines)
            if err != nil {
                t.common.error(err)
                continue
            }
        }
        if tt.name != "" {
            let mutable wg = sync::WaitGroup {}
            const N = 10
            wg.add(N)
            {
                let mutable j = 0
                while j < N {
                    concurrently { function(name: string) {
                        defer wg.done()
                        let (ips, err) = r.lookup_ip_addr(context::background(), name)
                        if err != nil {
                            t.common.error(err)
                            return
                        }
                        if ips.length() == 0 {
                            t.common.errorf("no records for %s", name)
                            return
                        }
                    }(tt.name) }
                    j += 1
                }
            }
            wg.wait()
        }
        let servers = conf.servers()
        if not slices::equal(servers, tt.servers) {
            t.common.errorf("#%d: got %v; want %v", i, servers, tt.servers)
            continue
        }
    }
}

let go_lookup_ip_with_resolver_config_tests: [struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean }] = [struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "jgahvsekduiv9bw4b3qhn4ykdfgj0493iohkrjfhdvhjiu4j",
    lines: ["options timeout:1 attempts:1", "nameserver 255.255.255.255"],
    error: &DNSError { name: "jgahvsekduiv9bw4b3qhn4ykdfgj0493iohkrjfhdvhjiu4j", server: "255.255.255.255:53", is_timeout: true },
    a: false,
    aaaa: false,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "jgahvsekduiv9bw4b3qhn4ykdfgj0493iohkrjfhdvhjiu4j",
    lines: ["options timeout:3 attempts:1", "nameserver 8.8.8.8"],
    error: &DNSError { name: "jgahvsekduiv9bw4b3qhn4ykdfgj0493iohkrjfhdvhjiu4j", server: "8.8.8.8:53", is_timeout: false },
    a: false,
    aaaa: false,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv4.google.com.",
    lines: ["nameserver 8.8.8.8", "nameserver 2001:4860:4860::8888"],
    error: nil,
    a: true,
    aaaa: false,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv4.google.com",
    lines: ["domain golang.org", "nameserver 2001:4860:4860::8888", "nameserver 8.8.8.8"],
    error: nil,
    a: true,
    aaaa: false,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv4.google.com",
    lines: ["search x.golang.org y.golang.org", "nameserver 2001:4860:4860::8888", "nameserver 8.8.8.8"],
    error: nil,
    a: true,
    aaaa: false,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv6.google.com.",
    lines: ["nameserver 2001:4860:4860::8888", "nameserver 8.8.8.8"],
    error: nil,
    a: false,
    aaaa: true,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv6.google.com",
    lines: ["domain golang.org", "nameserver 8.8.8.8", "nameserver 2001:4860:4860::8888"],
    error: nil,
    a: false,
    aaaa: true,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "ipv6.google.com",
    lines: ["search x.golang.org y.golang.org", "nameserver 8.8.8.8", "nameserver 2001:4860:4860::8888"],
    error: nil,
    a: false,
    aaaa: true,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "hostname.as112.net",
    lines: ["domain golang.org", "nameserver 2001:4860:4860::8888", "nameserver 8.8.8.8"],
    error: nil,
    a: true,
    aaaa: true,
}, struct { name: string, lines: [string], error: Error, a: boolean, aaaa: boolean } {
    name: "hostname.as112.net",
    lines: ["search x.golang.org y.golang.org", "nameserver 2001:4860:4860::8888", "nameserver 8.8.8.8"],
    error: nil,
    a: true,
    aaaa: true,
}]

export function test_go_lookup_ip_with_resolver_config(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let fake = FakeDNSServer { rh: function(n: string, s: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        when s is {
            "[2001:4860:4860::8888]:53" | "8.8.8.8:53" => {
                break
            }
            _ => {
                time::sleep(10 * time::MILLISECOND)
                return (dnsmessage::Message {}, os::err_deadline_exceeded)
            }
        }
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        for question in q.questions {
            when question.type is {
                dnsmessage::TYPE_A => {
                    when question.name.string() is {
                        "hostname.as112.net." => {
                            break
                        }
                        "ipv4.google.com." => {
                            r.answers = r.answers.appending(dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                                name: q.questions[0].name,
                                type: dnsmessage::TYPE_A,
                                class: dnsmessage::CLASS_INET,
                                length: 4,
                            }, body: &dnsmessage::AResource { a: test_addr } })
                        }
                        _ => {
                        }
                    }
                }
                dnsmessage::TYPE_AAAA => {
                    when question.name.string() is {
                        "hostname.as112.net." => {
                            break
                        }
                        "ipv6.google.com." => {
                            r.answers = r.answers.appending(dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                                name: q.questions[0].name,
                                type: dnsmessage::TYPE_AAAA,
                                class: dnsmessage::CLASS_INET,
                                length: 16,
                            }, body: &dnsmessage::AAAAResource { aaaa: test_addr6 } })
                        }
                    }
                }
            }
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    for tt in go_lookup_ip_with_resolver_config_tests {
        {
            let err = conf.write_and_update(tt.lines)
            if err != nil {
                t.common.error(err)
                continue
            }
        }
        let (addrs, err) = r.lookup_ip_addr(context::background(), tt.name)
        if err != nil {
            {
                let (err, ok) = try_as<&DNSError>(err)
                if not ok or (tt.error != nil and (err.name != (assert_as<&DNSError>(tt.error)).name or err.server != (assert_as<&DNSError>(tt.error)).server or err.is_timeout != (assert_as<&DNSError>(tt.error)).is_timeout)) {
                    t.common.errorf("got %v; want %v", err, tt.error)
                }
            }
            continue
        }
        if addrs.length() == 0 {
            t.common.errorf("no records for %s", tt.name)
        }
        if not tt.a and not tt.aaaa and addrs.length() > 0 {
            t.common.errorf("unexpected %v for %s", addrs, tt.name)
        }
        for addr in addrs {
            if not tt.a and addr.ip.to4() != nil {
                t.common.errorf("got %v; must not be IPv4 address", addr)
            }
            if not tt.aaaa and addr.ip.to16() != nil and addr.ip.to4() == nil {
                t.common.errorf("got %v; must not be IPv6 address", addr)
            }
        }
    }
}

// Test that goLookupIPOrder falls back to the host file when no DNS servers are available.
export function test_go_lookup_ip_order_fallback_to_file(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let fake = FakeDNSServer { rh: function(n: string, s: string, q: dnsmessage::Message, tm: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    {
        let err = conf.write_and_update([])
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/hosts"
    for order in [HOST_LOOKUP_FILES_DNS, HOST_LOOKUP_DNS_FILES] {
        let name = fmt::sprintf("order %v", order)
        let (_, _, mutable err) = r.go_lookup_ipcname_order(context::background(), "ip", "notarealhost", order, nil)
        if err == nil {
            t.common.errorf("%s: expected error while looking up name not in hosts file", name)
            continue
        }
        let mutable addrs: [IPAddr] = nil
        (addrs, _, err) = r.go_lookup_ipcname_order(context::background(), "ip", "thor", order, nil)
        if err != nil {
            t.common.errorf("%s: expected to successfully lookup host entry", name)
            continue
        }
        if addrs.length() != 1 {
            t.common.errorf("%s: expected exactly one result, but got %v", name, addrs)
            continue
        }
        {
            let got = addrs[0].string()
            let want = "127.1.1.1"
            if got != want {
                t.common.errorf("%s: address doesn't match expectation. got %v, want %v", name, got, want)
            }
        }
    }
}

// Issue 12712.
// When using search domains, return the error encountered
// querying the original name instead of an error encountered
// querying a generated name.
export function test_error_for_original_name_when_searching(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    const FQDN = "doesnotexist.domain"
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    {
        let err = conf.write_and_update(["search servfail"])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        when q.questions[0].name.string() is {
            FQDN + ".servfail." => {
                r.header.r_code = dnsmessage::R_CODE_SERVER_FAILURE
            }
            _ => {
                r.header.r_code = dnsmessage::R_CODE_NAME_ERROR
            }
        }
        return (r, nil)
    } }
    let cases: [struct { strict_errors: boolean, want_err: &DNSError }] = [struct { strict_errors: boolean, want_err: &DNSError } { strict_errors: true, want_err: &DNSError { name: FQDN, err: "server misbehaving", is_temporary: true } }, struct { strict_errors: boolean, want_err: &DNSError } { strict_errors: false, want_err: &DNSError { name: FQDN, err: err_no_such_host.error(), is_not_found: true } }]
    for tt in cases {
        let mutable r = Resolver { prefer_go: true, strict_errors: tt.strict_errors, dial: fake.dial_context }
        (_, err) = r.lookup_ip_addr(context::background(), FQDN)
        if err == nil {
            t.common.fatal("expected an error")
        }
        let want = tt.want_err
        {
            let (err, ok) = try_as<&DNSError>(err)
            if not ok or err.name != want.name or err.err != want.err or err.is_temporary != want.is_temporary {
                t.common.errorf("got %v; want %v", err, want)
            }
        }
    }
}

// Issue 15434. If a name server gives a lame referral, continue to the next.
export function test_ignore_lame_referrals(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    {
        let err = conf.write_and_update(["nameserver 192.0.2.1", "nameserver 192.0.2.2"])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fake = FakeDNSServer { rh: function(_: string, s: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        t.common.log(s, q)
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        if s == "192.0.2.2:53" {
            r.header.recursion_available = true
            if q.questions[0].type == dnsmessage::TYPE_A {
                r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: q.questions[0].name,
                    type: dnsmessage::TYPE_A,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::AResource { a: test_addr } }]
            }
        } else if s == "192.0.2.1:53" {
            if q.questions[0].type == dnsmessage::TYPE_A and strings::has_prefix(q.questions[0].name.string(), "empty.com.") {
                let mutable edns0_hdr = dnsmessage::ResourceHeader {}
                edns0_hdr.set_edns0(MAX_DNS_PACKET_SIZE, dnsmessage::R_CODE_SUCCESS, false)
                r.additionals = [dnsmessage::Resource { header: edns0_hdr, body: &dnsmessage::OPTResource {} }]
            }
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let mutable addrs: [IP] = nil
    (addrs, err) = r.lookup_ip(context::background(), "ip4", "www.golang.org")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = addrs.length()
        if got != 1 {
            t.common.fatalf("got %d addresses, want 1", got)
        }
    }
    {
        let got = addrs[0].string()
        let want = "192.0.2.1"
        if got != want {
            t.common.fatalf("got address %v, want %v", got, want)
        }
    }
    (_, err) = r.lookup_ip(context::background(), "ip4", "empty.com")
    let (de, ok) = try_as<&DNSError>(err)
    if not ok {
        t.common.fatalf("err = %#v; wanted a *net.DNSError", err)
    }
    if de.err != err_no_such_host.error() {
        t.common.fatalf("Err = %#v; wanted %q", de.err, err_no_such_host.error())
    }
}

export function benchmark_go_lookup_ip(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    let ctx = context::background()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            go_resolver.lookup_ip_addr(ctx, "www.example.com")
            i += 1
        }
    }
}

export function benchmark_go_lookup_ip_no_such_host(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    let ctx = context::background()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            go_resolver.lookup_ip_addr(ctx, "some.nonexistent")
            i += 1
        }
    }
}

export function benchmark_go_lookup_ip_with_broken_name_server(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        b.common.fatal(err)
    }
    defer conf.teardown()
    let lines = ["nameserver 203.0.113.254", "nameserver 8.8.8.8"]
    {
        let err = conf.write_and_update(lines)
        if err != nil {
            b.common.fatal(err)
        }
    }
    let ctx = context::background()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            go_resolver.lookup_ip_addr(ctx, "www.example.com")
            i += 1
        }
    }
}

struct FakeDNSServer {
    rh: (string, string, dnsmessage::Message, time::Time) -> (dnsmessage::Message, Error),
    always_tcp: boolean,
}

export function (server: &FakeDNSServer).dial_context(_: context::Context, n: string, s: string) -> (Conn, Error) {
    if server.always_tcp or n == "tcp" or n == "tcp4" or n == "tcp6" {
        return (&FakeDNSConn { tcp: true, server: server, n: n, s: s }, nil)
    }
    return (&FakeDNSPacketConn { fake_dns_conn: FakeDNSConn { tcp: false, server: server, n: n, s: s } }, nil)
}

struct FakeDNSConn {
    export conn: Conn,
    tcp: boolean,
    server: &FakeDNSServer,
    n: string,
    s: string,
    q: dnsmessage::Message,
    t: time::Time,
    buf: [byte],
}

export function (self_recv: FakeDNSConn).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: FakeDNSConn).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: FakeDNSConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: FakeDNSConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (f: &FakeDNSConn).close() -> Error {
    return nil
}

export function (mutable f: &FakeDNSConn).read(b: [byte]) -> (integer, Error) {
    if f.buf.length() > 0 {
        let n = b.copy_from(f.buf)
        f.buf = f.buf[n..]
        return (n, nil)
    }
    let (mutable resp, mutable err) = f.server.rh(f.n, f.s, f.q, f.t)
    if err != nil {
        return (0, err)
    }
    let mutable bb = ([byte])::with_length_and_capacity(2, 514)
    (bb, err) = resp.append_pack(bb)
    if err != nil {
        return (0, fmt::errorf("cannot marshal DNS message: %v", err))
    }
    if f.tcp {
        let l = bb.length() - 2
        bb[0] = (l >> 8) as byte
        bb[1] = l as byte
        f.buf = bb
        return f.read(b)
    }
    bb = bb[2..]
    if b.length() < bb.length() {
        return (0, errors::new("read would fragment DNS message"))
    }
    b.copy_from(bb)
    return (bb.length(), nil)
}

export function (mutable f: &FakeDNSConn).write(mutable b: [byte]) -> (integer, Error) {
    if f.tcp and b.length() >= 2 {
        b = b[2..]
    }
    if f.q.unpack(b) != nil {
        return (0, fmt::errorf("cannot unmarshal DNS message fake %s (%d)", f.n, b.length()))
    }
    return (b.length(), nil)
}

export function (mutable f: &FakeDNSConn).set_deadline(t: time::Time) -> Error {
    f.t = t
    return nil
}

struct FakeDNSPacketConn {
    export packet_conn: PacketConn,
    fake_dns_conn: FakeDNSConn,
}

export function (self_recv: FakeDNSPacketConn).local_addr() -> Addr {
    return self_recv.packet_conn.local_addr()
}

export function (self_recv: &FakeDNSPacketConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.fake_dns_conn.read(b)
}

export function (self_recv: FakeDNSPacketConn).read_from(p: [byte]) -> (integer, Addr, Error) {
    return self_recv.packet_conn.read_from(p)
}

export function (self_recv: FakeDNSPacketConn).remote_addr() -> Addr {
    return self_recv.fake_dns_conn.conn.remote_addr()
}

export function (self_recv: FakeDNSPacketConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_read_deadline(t)
}

export function (self_recv: FakeDNSPacketConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.packet_conn.set_write_deadline(t)
}

export function (self_recv: &FakeDNSPacketConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.fake_dns_conn.write(b)
}

export function (self_recv: FakeDNSPacketConn).write_to(p: [byte], addr: Addr) -> (integer, Error) {
    return self_recv.packet_conn.write_to(p, addr)
}

export function (mutable f: &FakeDNSPacketConn).set_deadline(t: time::Time) -> Error {
    return f.fake_dns_conn.set_deadline(t)
}

export function (mutable f: &FakeDNSPacketConn).close() -> Error {
    return f.fake_dns_conn.close()
}

// UDP round-tripper algorithm should ignore invalid DNS responses (issue 13281).
export function test_ignore_dns_forgeries(mutable t: &testing::T) {
    let (c, s) = pipe()
    concurrently { function() {
        let mutable b = ([byte])::with_length(MAX_DNS_PACKET_SIZE)
        let (n, mutable err) = s.read(b)
        if err != nil {
            t.common.error(err)
            return
        }
        let mutable msg = dnsmessage::Message {}
        if msg.unpack(b[..<n]) != nil {
            t.common.error("invalid DNS query:", err)
            return
        }
        s.write("garbage DNS response packet" as [byte])
        msg.header.response = true
        msg.header.id += 1
        {
            (b, err) = msg.pack()
            if err != nil {
                t.common.error("failed to pack DNS response:", err)
                return
            }
        }
        s.write(b)
        msg.header.id -= 1
        msg.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
            name: must_new_name("www.example.com."),
            type: dnsmessage::TYPE_A,
            class: dnsmessage::CLASS_INET,
            length: 4,
        }, body: &dnsmessage::AResource { a: test_addr } }]
        (b, err) = msg.pack()
        if err != nil {
            t.common.error("failed to pack DNS response:", err)
            return
        }
        s.write(b)
    }() }
    let mutable msg = dnsmessage::Message { header: dnsmessage::Header { id: 42 }, questions: [dnsmessage::Question { name: must_new_name("www.example.com."), type: dnsmessage::TYPE_A, class: dnsmessage::CLASS_INET }] }
    let (b, mutable err) = msg.pack()
    if err != nil {
        t.common.fatal("Pack failed:", err)
    }
    let mutable p = dnsmessage::Parser {}
    (p, _, err) = dns_packet_round_trip(c, 42, msg.questions[0], b)
    if err != nil {
        t.common.fatalf("dnsPacketRoundTrip failed: %v", err)
    }
    p.skip_all_questions()
    let mutable as: [dnsmessage::Resource] = nil
    (as, err) = p.all_answers()
    if err != nil {
        t.common.fatal("AllAnswers failed:", err)
    }
    {
        let got = (assert_as<&dnsmessage::AResource>(as[0].body)).a
        if got != test_addr {
            t.common.errorf("got address %v, want %v", got, test_addr)
        }
    }
}

// Issue 16865. If a name server times out, continue to the next.
export function test_retry_timeout(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    let test_conf = ["nameserver 192.0.2.1", "nameserver 192.0.2.2"]
    {
        let err = conf.write_and_update(test_conf)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable deadline0 = time::Time {}
    let fake = FakeDNSServer { rh: function(_: string, s: string, q: dnsmessage::Message, deadline: time::Time) -> (dnsmessage::Message, Error) {
        t.common.log(s, q, deadline)
        if deadline.is_zero() {
            t.common.error("zero deadline")
        }
        if s == "192.0.2.1:53" {
            deadline0 = deadline
            time::sleep(10 * time::MILLISECOND)
            return (dnsmessage::Message {}, os::err_deadline_exceeded)
        }
        if deadline.equal(deadline0) {
            t.common.error("deadline didn't change")
        }
        return (mock_txt_response(q), nil)
    } }
    let mutable r = &Resolver { prefer_go: true, dial: fake.dial_context }
    (_, err) = r.lookup_txt(context::background(), "www.golang.org")
    if err != nil {
        t.common.fatal(err)
    }
    if deadline0.is_zero() {
        t.common.error("deadline0 still zero", deadline0)
    }
}

export function test_rotate(t: &testing::T) {
    test_rotate_inner(t, false, ["192.0.2.1", "192.0.2.2"], ["192.0.2.1:53", "192.0.2.1:53", "192.0.2.1:53"])
    test_rotate_inner(t, true, ["192.0.2.1", "192.0.2.2"], ["192.0.2.1:53", "192.0.2.2:53", "192.0.2.1:53"])
}

function test_rotate_inner(mutable t: &testing::T, rotate: boolean, nameservers: [string], want_servers: [string]) {
    defer dns_wait_group.wait()
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    let mutable conf_lines: [string] = nil
    for ns in nameservers {
        conf_lines = conf_lines.appending("nameserver " + ns)
    }
    if rotate {
        conf_lines = conf_lines.appending("options rotate")
    }
    {
        let err = conf.write_and_update(conf_lines)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable used_servers: [string] = nil
    let fake = FakeDNSServer { rh: function(_: string, s: string, q: dnsmessage::Message, deadline: time::Time) -> (dnsmessage::Message, Error) {
        used_servers = used_servers.appending(s)
        return (mock_txt_response(q), nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    {
        let mutable i = 0
        while i < nameservers.length() + 1 {
            {
                let (_, err) = r.lookup_txt(context::background(), "www.golang.org")
                if err != nil {
                    t.common.fatal(err)
                }
            }
            i += 1
        }
    }
    if not slices::equal(used_servers, want_servers) {
        t.common.errorf("rotate=%t got used servers:\n%v\nwant:\n%v", rotate, used_servers, want_servers)
    }
}

function mock_txt_response(q: dnsmessage::Message) -> dnsmessage::Message {
    let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, recursion_available: true }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_TXT, class: dnsmessage::CLASS_INET }, body: &dnsmessage::TXTResource { txt: ["ok"] } }] }
    return r
}

// Issue 17448. With StrictErrors enabled, temporary errors should make
// LookupIP fail rather than return a partial result.
export function test_strict_errors_lookup_ip(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    let conf_data = ["nameserver 192.0.2.53", "search x.golang.org y.golang.org"]
    {
        let err = conf.write_and_update(conf_data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const NAME = "test-issue19592"
    const SERVER = "192.0.2.53:53"
    const SEARCH_X = "test-issue19592.x.golang.org."
    const SEARCH_Y = "test-issue19592.y.golang.org."
    const IP4 = "192.0.2.1"
    const IP6 = "2001:db8::1"
    type ResolveWhichEnum = integer
    const RESOLVE_OK: ResolveWhichEnum = 0
    const RESOLVE_OP_ERROR: ResolveWhichEnum = 1
    const RESOLVE_SERVFAIL: ResolveWhichEnum = 2
    const RESOLVE_TIMEOUT: ResolveWhichEnum = 3
    let make_temp_error = function(err: string) -> Error {
        return &DNSError { err: err, name: NAME, server: SERVER, is_temporary: true }
    }
    let make_timeout = function() -> Error {
        return &DNSError { err: os::err_deadline_exceeded.error(), name: NAME, server: SERVER, is_timeout: true, is_temporary: true }
    }
    let make_nx_domain = function() -> Error {
        return &DNSError { err: err_no_such_host.error(), name: NAME, server: SERVER, is_not_found: true }
    }
    let cases: [struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] }] = [struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } { desc: "No errors", resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
        return RESOLVE_OK
    }, want_i_ps: [IP4, IP6] }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchX error fails in strict mode",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_X {
                return RESOLVE_TIMEOUT
            }
            return RESOLVE_OK
        },
        want_strict_err: make_timeout(),
        want_i_ps: [IP4, IP6],
    }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchX IPv4-only timeout fails in strict mode",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_X and quest.type == dnsmessage::TYPE_A {
                return RESOLVE_TIMEOUT
            }
            return RESOLVE_OK
        },
        want_strict_err: make_timeout(),
        want_i_ps: [IP4, IP6],
    }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchX IPv6-only servfail fails in strict mode",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_X and quest.type == dnsmessage::TYPE_AAAA {
                return RESOLVE_SERVFAIL
            }
            return RESOLVE_OK
        },
        want_strict_err: make_temp_error("server misbehaving"),
        want_i_ps: [IP4, IP6],
    }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchY error always fails",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_Y {
                return RESOLVE_TIMEOUT
            }
            return RESOLVE_OK
        },
        want_strict_err: make_timeout(),
        want_lax_err: make_nx_domain(),
    }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchY IPv4-only socket error fails in strict mode",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_Y and quest.type == dnsmessage::TYPE_A {
                return RESOLVE_OP_ERROR
            }
            return RESOLVE_OK
        },
        want_strict_err: make_temp_error("write: socket on fire"),
        want_i_ps: [IP6],
    }, struct { desc: string, resolve_which: (dnsmessage::Question) -> ResolveWhichEnum, want_strict_err: Error, want_lax_err: Error, want_i_ps: [string] } {
        desc: "searchY IPv6-only timeout fails in strict mode",
        resolve_which: function(quest: dnsmessage::Question) -> ResolveWhichEnum {
            if quest.name.string() == SEARCH_Y and quest.type == dnsmessage::TYPE_AAAA {
                return RESOLVE_TIMEOUT
            }
            return RESOLVE_OK
        },
        want_strict_err: make_timeout(),
        want_i_ps: [IP4],
    }]
    for (i, tt) in cases {
        let fake = FakeDNSServer { rh: function(_: string, s: string, q: dnsmessage::Message, deadline: time::Time) -> (dnsmessage::Message, Error) {
            t.common.log(s, q)
            when tt.resolve_which(q.questions[0]) is {
                RESOLVE_OK => {
                }
                RESOLVE_OP_ERROR => {
                    return (dnsmessage::Message {}, &OpError { op: "write", err: fmt::errorf("socket on fire") })
                }
                RESOLVE_SERVFAIL => {
                    return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SERVER_FAILURE }, questions: q.questions }, nil)
                }
                RESOLVE_TIMEOUT => {
                    return (dnsmessage::Message {}, os::err_deadline_exceeded)
                }
                _ => {
                    t.common.fatal("Impossible resolveWhich")
                }
            }
            when q.questions[0].name.string() is {
                SEARCH_X | NAME + "." => {
                    return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_NAME_ERROR }, questions: q.questions }, nil)
                }
                SEARCH_Y => {
                }
                _ => {
                    return (dnsmessage::Message {}, fmt::errorf("Unexpected Name: %v", q.questions[0].name))
                }
            }
            let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
            when q.questions[0].type is {
                dnsmessage::TYPE_A => {
                    r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                        name: q.questions[0].name,
                        type: dnsmessage::TYPE_A,
                        class: dnsmessage::CLASS_INET,
                        length: 4,
                    }, body: &dnsmessage::AResource { a: test_addr } }]
                }
                dnsmessage::TYPE_AAAA => {
                    r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                        name: q.questions[0].name,
                        type: dnsmessage::TYPE_AAAA,
                        class: dnsmessage::CLASS_INET,
                        length: 16,
                    }, body: &dnsmessage::AAAAResource { aaaa: test_addr6 } }]
                }
                _ => {
                    return (dnsmessage::Message {}, fmt::errorf("Unexpected Type: %v", q.questions[0].type))
                }
            }
            return (r, nil)
        } }
        for strict in [true, false] {
            let mutable r = Resolver { prefer_go: true, strict_errors: strict, dial: fake.dial_context }
            let (ips, err) = r.lookup_ip_addr(context::background(), NAME)
            let mutable want_err: Error = nil
            if strict {
                want_err = tt.want_strict_err
            } else {
                want_err = tt.want_lax_err
            }
            if not reflect::deep_equal(err, want_err) {
                t.common.errorf("#%d (%s) strict=%v: got err %#v; want %#v", i, tt.desc, strict, err, want_err)
            }
            let mutable got_i_ps = ({string: struct {}})::new()
            for ip in ips {
                got_i_ps[ip.string()] = struct {}
            }
            let mutable want_i_ps = ({string: struct {}})::new()
            if want_err == nil {
                for ip in tt.want_i_ps {
                    want_i_ps[ip] = struct {}
                }
            }
            if not maps::equal(got_i_ps, want_i_ps) {
                t.common.errorf("#%d (%s) strict=%v: got ips %v; want %v", i, tt.desc, strict, got_i_ps, want_i_ps)
            }
        }
    }
}

// Issue 17448. With StrictErrors enabled, temporary errors should make
// LookupTXT stop walking the search list.
export function test_strict_errors_lookup_txt(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    let conf_data = ["nameserver 192.0.2.53", "search x.golang.org y.golang.org"]
    {
        let err = conf.write_and_update(conf_data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const NAME = "test"
    const SERVER = "192.0.2.53:53"
    const SEARCH_X = "test.x.golang.org."
    const SEARCH_Y = "test.y.golang.org."
    const TXT = "Hello World"
    let fake = FakeDNSServer { rh: function(_: string, s: string, q: dnsmessage::Message, deadline: time::Time) -> (dnsmessage::Message, Error) {
        t.common.log(s, q)
        when q.questions[0].name.string() is {
            SEARCH_X => {
                return (dnsmessage::Message {}, os::err_deadline_exceeded)
            }
            SEARCH_Y => {
                return (mock_txt_response(q), nil)
            }
            _ => {
                return (dnsmessage::Message {}, fmt::errorf("Unexpected Name: %v", q.questions[0].name))
            }
        }
    } }
    for strict in [true, false] {
        let mutable r = Resolver { strict_errors: strict, dial: fake.dial_context }
        let (mutable p, _, mutable err) = r.lookup(context::background(), NAME, dnsmessage::TYPE_TXT, nil)
        let mutable want_err: Error = nil
        let mutable want_r_rs: integer = 0
        if strict {
            want_err = &DNSError { err: os::err_deadline_exceeded.error(), name: NAME, server: SERVER, is_timeout: true, is_temporary: true }
        } else {
            want_r_rs = 1
        }
        if not reflect::deep_equal(err, want_err) {
            t.common.errorf("strict=%v: got err %#v; want %#v", strict, err, want_err)
        }
        let mutable a: [dnsmessage::Resource] = nil
        (a, err) = p.all_answers()
        if err != nil {
            a = nil
        }
        if a.length() != want_r_rs {
            t.common.errorf("strict=%v: got %v; want %v", strict, a.length(), want_r_rs)
        }
    }
}

// Test for a race between uninstalling the test hooks and closing a
// socket connection. This used to fail when testing with -race.
export function test_dns_goroutine_race(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let fake = FakeDNSServer { rh: function(n: string, s: string, q: dnsmessage::Message, t: time::Time) -> (dnsmessage::Message, Error) {
        time::sleep(10 * time::MICROSECOND)
        return (dnsmessage::Message {}, os::err_deadline_exceeded)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (ctx, cancel) = context::with_timeout(context::background(), 2 * time::MICROSECOND)
    defer cancel()
    let (_, err) = r.lookup_ip_addr(ctx, "where.are.they.now")
    if err == nil {
        t.common.fatal("fake DNS lookup unexpectedly succeeded")
    }
}

function lookup_with_fake(fake: FakeDNSServer, name: string, typ: dnsmessage::Type) -> Error {
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let conf = get_system_dns_config()
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, _, err) = r.try_one_name(ctx, conf, name, typ)
    return err
}

// Issue 8434: verify that Temporary returns true on an error when rcode
// is SERVFAIL
export function test_issue8434(mutable t: &testing::T) {
    let err = lookup_with_fake(FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SERVER_FAILURE }, questions: q.questions }, nil)
    } }, "golang.org.", dnsmessage::TYPE_ALL)
    if err == nil {
        t.common.fatal("expected an error")
    }
    {
        let (ne, ok) = try_as<ErrorValue>(err)
        if not ok {
            t.common.fatalf("err = %#v; wanted something supporting net.Error", err)
        } else if not ne.temporary() {
            t.common.fatalf("Temporary = false for err = %#v; want Temporary == true", err)
        }
    }
    {
        let (de, ok) = try_as<&DNSError>(err)
        if not ok {
            t.common.fatalf("err = %#v; wanted a *net.DNSError", err)
        } else if not de.is_temporary {
            t.common.fatalf("IsTemporary = false for err = %#v; want IsTemporary == true", err)
        }
    }
}

export function test_issue_no_such_host_exists(mutable t: &testing::T) {
    let err = lookup_with_fake(FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_NAME_ERROR }, questions: q.questions }, nil)
    } }, "golang.org.", dnsmessage::TYPE_ALL)
    if err == nil {
        t.common.fatal("expected an error")
    }
    {
        let (_, ok) = try_as<ErrorValue>(err)
        if not ok {
            t.common.fatalf("err = %#v; wanted something supporting net.Error", err)
        }
    }
    {
        let (de, ok) = try_as<&DNSError>(err)
        if not ok {
            t.common.fatalf("err = %#v; wanted a *net.DNSError", err)
        } else if not de.is_not_found {
            t.common.fatalf("IsNotFound = false for err = %#v; want IsNotFound == true", err)
        }
    }
}

// test_no_such_host verifies that tryOneName works correctly when the domain does
// not exist.
// Issue 12778: verify that NXDOMAIN without RA bit errors as "no such host"
// and not "server misbehaving"
// Issue 25336: verify that NXDOMAIN errors fail fast.
// Issue 27525: verify that empty answers fail fast.
export function test_no_such_host(mutable t: &testing::T) {
    let tests: [struct { name: string, f: (string, string, dnsmessage::Message, time::Time) -> (dnsmessage::Message, Error) }] = [struct { name: string, f: (string, string, dnsmessage::Message, time::Time) -> (dnsmessage::Message, Error) } { name: "NXDOMAIN", f: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        return (dnsmessage::Message { header: dnsmessage::Header {
            id: q.header.id,
            response: true,
            r_code: dnsmessage::R_CODE_NAME_ERROR,
            recursion_available: false,
        }, questions: q.questions }, nil)
    } }, struct { name: string, f: (string, string, dnsmessage::Message, time::Time) -> (dnsmessage::Message, Error) } { name: "no answers", f: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        return (dnsmessage::Message { header: dnsmessage::Header {
            id: q.header.id,
            response: true,
            r_code: dnsmessage::R_CODE_SUCCESS,
            recursion_available: false,
            authoritative: true,
        }, questions: q.questions }, nil)
    } }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable lookups = 0
            let err = lookup_with_fake(FakeDNSServer { rh: function(n: string, s: string, q: dnsmessage::Message, d: time::Time) -> (dnsmessage::Message, Error) {
                lookups += 1
                return test.f(n, s, q, d)
            } }, ".", dnsmessage::TYPE_ALL)
            if lookups != 1 {
                t.common.errorf("got %d lookups, wanted 1", lookups)
            }
            if err == nil {
                t.common.fatal("expected an error")
            }
            let (de, ok) = try_as<&DNSError>(err)
            if not ok {
                t.common.fatalf("err = %#v; wanted a *net.DNSError", err)
            }
            if de.err != err_no_such_host.error() {
                t.common.fatalf("Err = %#v; wanted %q", de.err, err_no_such_host.error())
            }
            if not de.is_not_found {
                t.common.fatalf("IsNotFound = %v wanted true", de.is_not_found)
            }
        })
    }
}

// Issue 26573: verify that Conns that don't implement PacketConn are treated
// as streams even when udp was requested.
export function test_dns_dial_tcp(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions }
        return (r, nil)
    }, always_tcp: true }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let ctx = context::background()
    let (_, _, err) = r.exchange(ctx, "0.0.0.0", must_question("com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), time::SECOND, USE_UDP_OR_TCP, false)
    if err != nil {
        t.common.fatal("exchange failed:", err)
    }
}

// Issue 27763: verify that two strings in one TXT record are concatenated.
export function test_txt_record_two_strings(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_A, class: dnsmessage::CLASS_INET }, body: &dnsmessage::TXTResource { txt: ["string1 ", "string2"] } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_A, class: dnsmessage::CLASS_INET }, body: &dnsmessage::TXTResource { txt: ["onestring"] } }] }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (txt, err) = r.lookup_txt_inner(context::background(), "golang.org")
    if err != nil {
        t.common.fatal("LookupTXT failed:", err)
    }
    {
        let want = 2
        if txt.length() != want {
            t.common.fatalf("len(txt), got %d, want %d", txt.length(), want)
        }
    }
    {
        let want = "string1 string2"
        if txt[0] != want {
            t.common.errorf("txt[0], got %q, want %q", txt[0], want)
        }
    }
    {
        let want = "onestring"
        if txt[1] != want {
            t.common.errorf("txt[1], got %q, want %q", txt[1], want)
        }
    }
}

// Issue 29644: support single-request resolv.conf option in pure Go resolver.
// The A and AAAA queries will be sent sequentially, not in parallel.
export function test_single_request_lookup(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    let mutable firstcalled: int32 = 0
    let ipv4: int32 = 1
    let ipv6: int32 = 2
    let fake = FakeDNSServer { rh: function(n: string, s: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: q.questions }
        for question in q.questions {
            when question.type is {
                dnsmessage::TYPE_A => {
                    if question.name.string() == "slowipv4.example.net." {
                        time::sleep(10 * time::MILLISECOND)
                    }
                    if not atomic::compare_and_swap_int32(&firstcalled, 0, ipv4) {
                        t.common.errorf("the A query was received after the AAAA query !")
                    }
                    r.answers = r.answers.appending(dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                        name: q.questions[0].name,
                        type: dnsmessage::TYPE_A,
                        class: dnsmessage::CLASS_INET,
                        length: 4,
                    }, body: &dnsmessage::AResource { a: test_addr } })
                }
                dnsmessage::TYPE_AAAA => {
                    atomic::compare_and_swap_int32(&firstcalled, 0, ipv6)
                    r.answers = r.answers.appending(dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                        name: q.questions[0].name,
                        type: dnsmessage::TYPE_AAAA,
                        class: dnsmessage::CLASS_INET,
                        length: 16,
                    }, body: &dnsmessage::AAAAResource { aaaa: test_addr6 } })
                }
            }
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    {
        let err = conf.write_and_update(["options single-request"])
        if err != nil {
            t.common.fatal(err)
        }
    }
    for name in ["hostname.example.net", "slowipv4.example.net"] {
        firstcalled = 0
        let (_, err) = r.lookup_ip_addr(context::background(), name)
        if err != nil {
            t.common.error(err)
        }
    }
}

// Issue 29358. Add configuration knob to force TCP-only DNS requests in the pure Go resolver.
export function test_dns_use_tcp(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions }
        if n == "udp" {
            t.common.fatal("udp protocol was used instead of tcp")
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (_, _, err) = r.exchange(ctx, "0.0.0.0", must_question("com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), time::SECOND, USE_TCP_ONLY, false)
    if err != nil {
        t.common.fatal("exchange failed:", err)
    }
}

export function test_dns_use_tcp_truncated(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS, truncated: true }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
            name: q.questions[0].name,
            type: dnsmessage::TYPE_A,
            class: dnsmessage::CLASS_INET,
            length: 4,
        }, body: &dnsmessage::AResource { a: test_addr } }] }
        if n == "udp" {
            t.common.fatal("udp protocol was used instead of tcp")
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable p, _, mutable err) = r.exchange(ctx, "0.0.0.0", must_question("com.", dnsmessage::TYPE_ALL, dnsmessage::CLASS_INET), time::SECOND, USE_TCP_ONLY, false)
    if err != nil {
        t.common.fatal("exchange failed:", err)
    }
    let mutable a: [dnsmessage::Resource] = nil
    (a, err) = p.all_answers()
    if err != nil {
        t.common.fatalf("unexpected error %v getting all answers", err)
    }
    if a.length() != 1 {
        t.common.fatalf("got %d answers; want 1", a.length())
    }
}

// Issue 34660: PTR response with non-PTR answers should ignore non-PTR
export function test_pt_rand_non_ptr(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_PTR, class: dnsmessage::CLASS_INET }, body: &dnsmessage::PTRResource { ptr: dnsmessage::must_new_name("golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_TXT, class: dnsmessage::CLASS_INET }, body: &dnsmessage::TXTResource { txt: ["PTR 8 6 60 ..."] } }] }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (names, err) = r.lookup_addr_inner(context::background(), "192.0.2.123")
    if err != nil {
        t.common.fatalf("LookupAddr: %v", err)
    }
    {
        let want = ["golang.org."]
        if not slices::equal(names, want) {
            t.common.errorf("names = %q; want %q", names, want)
        }
    }
}

export function test_cve202133195(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS, recursion_available: true }, questions: q.questions }
        when q.questions[0].type is {
            dnsmessage::TYPE_CNAME => {
                r.answers = []
            }
            dnsmessage::TYPE_A => {
                r.answers = r.answers.appending(dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("<html>.golang.org."),
                    type: dnsmessage::TYPE_A,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::AResource { a: test_addr } })
            }
            dnsmessage::TYPE_SRV => {
                let mutable n = q.questions[0].name
                if n.string() == "_hdr._tcp.golang.org." {
                    n = dnsmessage::must_new_name("<html>.golang.org.")
                }
                r.answers = r.answers.appending_all([dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: n, type: dnsmessage::TYPE_SRV, class: dnsmessage::CLASS_INET, length: 4 }, body: &dnsmessage::SRVResource { target: dnsmessage::must_new_name("<html>.golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: n, type: dnsmessage::TYPE_SRV, class: dnsmessage::CLASS_INET, length: 4 }, body: &dnsmessage::SRVResource { target: dnsmessage::must_new_name("good.golang.org.") } }])
            }
            dnsmessage::TYPE_MX => {
                r.answers = r.answers.appending_all([dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("<html>.golang.org."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("<html>.golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("good.golang.org."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("good.golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("127.0.0.1."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("127.0.0.1.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("1.2.3.4.5."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("1.2.3.4.5.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("2001:4860:0:2001::68."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("2001:4860:0:2001::68.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("2001:4860:0:2001::68%zone."),
                    type: dnsmessage::TYPE_MX,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name("2001:4860:0:2001::68%zone.") } }])
            }
            dnsmessage::TYPE_NS => {
                r.answers = r.answers.appending_all([dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("<html>.golang.org."),
                    type: dnsmessage::TYPE_NS,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::NSResource { ns: dnsmessage::must_new_name("<html>.golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("good.golang.org."),
                    type: dnsmessage::TYPE_NS,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::NSResource { ns: dnsmessage::must_new_name("good.golang.org.") } }])
            }
            dnsmessage::TYPE_PTR => {
                r.answers = r.answers.appending_all([dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("<html>.golang.org."),
                    type: dnsmessage::TYPE_PTR,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::PTRResource { ptr: dnsmessage::must_new_name("<html>.golang.org.") } }, dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                    name: dnsmessage::must_new_name("good.golang.org."),
                    type: dnsmessage::TYPE_PTR,
                    class: dnsmessage::CLASS_INET,
                    length: 4,
                }, body: &dnsmessage::PTRResource { ptr: dnsmessage::must_new_name("good.golang.org.") } }])
            }
        }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let original_default = default_resolver
    default_resolver = &r
    defer function() {
        default_resolver = original_default
    }()
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/hosts"
    let tests: [struct { name: string, f: (&testing::T) -> unit }] = [struct { name: string, f: (&testing::T) -> unit } { name: "CNAME", f: function(mutable t: &testing::T) {
        let mutable expected_err = &DNSError { err: err_malformed_dns_records_detail, name: "golang.org" }
        let (_, mutable err) = r.lookup_cname(context::background(), "golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        (_, err) = lookup_cname("golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
    } }, struct { name: string, f: (&testing::T) -> unit } { name: "SRV (bad record)", f: function(mutable t: &testing::T) {
        let expected: [&SRV] = [&SRV { "good.golang.org." }]
        let mutable expected_err = &DNSError { err: err_malformed_dns_records_detail, name: "golang.org" }
        let (_, mutable records, mutable err) = r.lookup_srv(context::background(), "target", "tcp", "golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        if not reflect::deep_equal(records, expected) {
            t.common.error("Unexpected record set")
        }
        (_, records, err) = lookup_srv("target", "tcp", "golang.org")
        if err.error() != expected_err.error() {
            t.common.errorf("unexpected error: %s", err)
        }
        if not reflect::deep_equal(records, expected) {
            t.common.error("Unexpected record set")
        }
    } }, struct { name: string, f: (&testing::T) -> unit } { name: "SRV (bad header)", f: function(mutable t: &testing::T) {
        let (_, _, mutable err) = r.lookup_srv(context::background(), "hdr", "tcp", "golang.org.")
        {
            let expected = "lookup golang.org.: SRV header name is invalid"
            if err == nil or err.error() != expected {
                t.common.errorf("Resolver.LookupSRV returned unexpected error, got %q, want %q", err, expected)
            }
        }
        (_, _, err) = lookup_srv("hdr", "tcp", "golang.org.")
        {
            let expected = "lookup golang.org.: SRV header name is invalid"
            if err == nil or err.error() != expected {
                t.common.errorf("LookupSRV returned unexpected error, got %q, want %q", err, expected)
            }
        }
    } }, struct { name: string, f: (&testing::T) -> unit } { name: "MX", f: function(mutable t: &testing::T) {
        let expected = ["127.0.0.1.", "2001:4860:0:2001::68.", "good.golang.org."]
        let mutable expected_err = &DNSError { err: err_malformed_dns_records_detail, name: "golang.org" }
        let (mutable records, mutable err) = r.lookup_mx(context::background(), "golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        let hosts = function(records: [&MX]) -> [string] {
            let mutable got: [string] = nil
            for mx in records {
                got = got.appending(mx.host)
            }
            slices::sort(got)
            return got
        }
        let mutable got = hosts(records)
        if not slices::equal(got, expected) {
            t.common.errorf("Unexpected record set: got %v, want %v", got, expected)
        }
        (records, err) = lookup_mx("golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        got = hosts(records)
        if not slices::equal(got, expected) {
            t.common.errorf("Unexpected record set: got %v, want %v", got, expected)
        }
    } }, struct { name: string, f: (&testing::T) -> unit } { name: "NS", f: function(mutable t: &testing::T) {
        let expected: [&NS] = [&NS { "good.golang.org." }]
        let mutable expected_err = &DNSError { err: err_malformed_dns_records_detail, name: "golang.org" }
        let (mutable records, mutable err) = r.lookup_ns(context::background(), "golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        if not reflect::deep_equal(records, expected) {
            t.common.error("Unexpected record set")
        }
        (records, err) = lookup_ns("golang.org")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        if not reflect::deep_equal(records, expected) {
            t.common.error("Unexpected record set")
        }
    } }, struct { name: string, f: (&testing::T) -> unit } { name: "Addr", f: function(mutable t: &testing::T) {
        let expected = ["good.golang.org."]
        let mutable expected_err = &DNSError { err: err_malformed_dns_records_detail, name: "192.0.2.42" }
        let (mutable records, mutable err) = r.lookup_addr(context::background(), "192.0.2.42")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        if not slices::equal(records, expected) {
            t.common.error("Unexpected record set")
        }
        (records, err) = lookup_addr("192.0.2.42")
        if err.error() != expected_err.error() {
            t.common.fatalf("unexpected error: %s", err)
        }
        if not slices::equal(records, expected) {
            t.common.error("Unexpected record set")
        }
    } }]
    for tc in tests {
        t.run(tc.name, tc.f)
    }
}

export function test_null_mx(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_MX, class: dnsmessage::CLASS_INET }, body: &dnsmessage::MXResource { mx: dnsmessage::must_new_name(".") } }] }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (rrset, err) = r.lookup_mx(context::background(), "golang.org")
    if err != nil {
        t.common.fatalf("LookupMX: %v", err)
    }
    {
        let want: [&MX] = [&MX { host: "." }]
        if not reflect::deep_equal(rrset, want) {
            let mutable records = []
            for rr in rrset {
                records = records.appending(fmt::sprintf("%v", rr))
            }
            t.common.errorf("records = [%v]; want [%v]", strings::join(records, " "), want[0])
        }
    }
}

export function test_root_ns(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(n: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: dnsmessage::TYPE_NS, class: dnsmessage::CLASS_INET }, body: &dnsmessage::NSResource { ns: dnsmessage::must_new_name("i.root-servers.net.") } }] }
        return (r, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let (rrset, err) = r.lookup_ns(context::background(), ".")
    if err != nil {
        t.common.fatalf("LookupNS: %v", err)
    }
    {
        let want: [&NS] = [&NS { host: "i.root-servers.net." }]
        if not reflect::deep_equal(rrset, want) {
            let mutable records = []
            for rr in rrset {
                records = records.appending(fmt::sprintf("%v", rr))
            }
            t.common.errorf("records = [%v]; want [%v]", strings::join(records, " "), want[0])
        }
    }
}

export function test_go_lookup_ipcname_order_hosts_aliases_files_only_mode(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/aliases"
    let mode = HOST_LOOKUP_FILES
    for v in lookup_static_host_aliases_test {
        test_go_lookup_ipcname_order_hosts_aliases(t, mode, v.lookup, abs_domain_name(v.res))
    }
}

export function test_go_lookup_ipcname_order_hosts_aliases_files_dns_mode(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/aliases"
    let mode = HOST_LOOKUP_FILES_DNS
    for v in lookup_static_host_aliases_test {
        test_go_lookup_ipcname_order_hosts_aliases(t, mode, v.lookup, abs_domain_name(v.res))
    }
}

let go_lookup_ipcname_order_dns_files_mode_tests: [struct { lookup: string, res: string }] = [struct { lookup: string, res: string } { lookup: "invalid.invalid", res: "invalid.test" }]

export function test_go_lookup_ipcname_order_hosts_aliases_dns_files_mode(t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    hosts_file_path = "testdata/aliases"
    let mode = HOST_LOOKUP_DNS_FILES
    for v in go_lookup_ipcname_order_dns_files_mode_tests {
        test_go_lookup_ipcname_order_hosts_aliases(t, mode, v.lookup, abs_domain_name(v.res))
    }
}

function test_go_lookup_ipcname_order_hosts_aliases(mutable t: &testing::T, mode: HostLookupOrder, lookup: string, lookup_res: string) {
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let answers: [dnsmessage::Resource] = nil
        if mode != HOST_LOOKUP_DNS_FILES {
            t.common.fatal("received unexpected DNS query")
        }
        return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true }, questions: [q.questions[0]], answers: answers }, nil)
    } }
    let mutable r = Resolver { prefer_go: true, dial: fake.dial_context }
    let ins = [lookup, abs_domain_name(lookup), strings::to_lower(lookup), strings::to_upper(lookup)]
    for in in ins {
        let (_, res, err) = r.go_lookup_ipcname_order(context::background(), "ip", in, mode, nil)
        if err != nil {
            t.common.errorf("expected err == nil, but got error: %v", err)
        }
        if res.string() != lookup_res {
            t.common.errorf("goLookupIPCNAMEOrder(%v): got %v, want %v", in, res, lookup_res)
        }
    }
}

// Test that we advertise support for a larger DNS packet size.
// This isn't a great test as it just tests the dnsmessage package
// against itself.
export function test_dns_packet_size(mutable t: &testing::T) {
    t.run("enabled", function(t: &testing::T) {
        test_dns_packet_size_inner(t, false)
    })
    t.run("disabled", function(t: &testing::T) {
        test_dns_packet_size_inner(t, true)
    })
}

function test_dns_packet_size_inner(mutable t: &testing::T, disable: boolean) {
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        if disable {
            if q.additionals.length() > 0 {
                t.common.error("unexpected additional record")
            }
        } else {
            if q.additionals.length() == 0 {
                t.common.error("missing EDNS record")
            } else {
                {
                    let (opt, ok) = try_as<&dnsmessage::OPTResource>(q.additionals[0].body)
                    if not ok {
                        t.common.errorf("additional record type %T, expected OPTResource", q.additionals[0])
                    } else if opt.options.length() != 0 {
                        t.common.errorf("found %d Options, expected none", opt.options.length())
                    } else {
                        let got = q.additionals[0].header.class as integer
                        t.common.logf("EDNS packet size == %d", got)
                        if got != MAX_DNS_PACKET_SIZE {
                            t.common.errorf("EDNS packet size == %d, want %d", got, MAX_DNS_PACKET_SIZE)
                        }
                    }
                }
            }
        }
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions }
        if q.questions[0].type == dnsmessage::TYPE_A {
            r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                name: q.questions[0].name,
                type: dnsmessage::TYPE_A,
                class: dnsmessage::CLASS_INET,
                length: 4,
            }, body: &dnsmessage::AResource { a: test_addr } }]
        }
        return (r, nil)
    } }
    if disable {
        t.setenv("GODEBUG", "netedns0=0")
    }
    let mutable r = &Resolver { prefer_go: true, dial: fake.dial_context }
    {
        let (_, err) = r.lookup_ip_addr(context::background(), "go.dev")
        if err != nil {
            t.common.errorf("lookup failed: %v", err)
        }
    }
}

export function test_long_dns_names(mutable t: &testing::T) {
    const LONG_DN_SSUFFIX = ".go.dev."
    const LONG_DN_SSUFFIX_NO_ENDING_DOT = ".go.dev"
    let long_dns_prefix = strings::repeat("verylongdomainlabel.", 20)
    let long_dns_names_tests: [struct { req: string, fail: boolean }] = [
        struct { req: string, fail: boolean } { req: long_dns_prefix[..<255 - LONG_DN_SSUFFIX.length()] + LONG_DN_SSUFFIX, fail: true },
        struct { req: string, fail: boolean } { req: long_dns_prefix[..<254 - LONG_DN_SSUFFIX.length()] + LONG_DN_SSUFFIX },
        struct { req: string, fail: boolean } { req: long_dns_prefix[..<253 - LONG_DN_SSUFFIX.length()] + LONG_DN_SSUFFIX },
        struct { req: string, fail: boolean } { req: long_dns_prefix[..<253 - LONG_DN_SSUFFIX_NO_ENDING_DOT.length()] + LONG_DN_SSUFFIX_NO_ENDING_DOT },
        struct { req: string, fail: boolean } { req: long_dns_prefix[..<254 - LONG_DN_SSUFFIX_NO_ENDING_DOT.length()] + LONG_DN_SSUFFIX_NO_ENDING_DOT, fail: true }
    ]
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions, answers: [dnsmessage::Resource { header: dnsmessage::ResourceHeader { name: q.questions[0].name, type: q.questions[0].type, class: dnsmessage::CLASS_INET } }] }
        when q.questions[0].type is {
            dnsmessage::TYPE_A => {
                r.answers[0].body = &dnsmessage::AResource { a: test_addr }
            }
            dnsmessage::TYPE_AAAA => {
                r.answers[0].body = &dnsmessage::AAAAResource { aaaa: test_addr6 }
            }
            dnsmessage::TYPE_TXT => {
                r.answers[0].body = &dnsmessage::TXTResource { txt: ["."] }
            }
            dnsmessage::TYPE_MX => {
                r.answers[0].body = &dnsmessage::MXResource { mx: dnsmessage::must_new_name("go.dev.") }
            }
            dnsmessage::TYPE_NS => {
                r.answers[0].body = &dnsmessage::NSResource { ns: dnsmessage::must_new_name("go.dev.") }
            }
            dnsmessage::TYPE_SRV => {
                r.answers[0].body = &dnsmessage::SRVResource { target: dnsmessage::must_new_name("go.dev.") }
            }
            dnsmessage::TYPE_CNAME => {
                r.answers[0].body = &dnsmessage::CNAMEResource { cname: dnsmessage::must_new_name("fake.cname.") }
            }
            _ => {
                panic("unknown dnsmessage type")
            }
        }
        return (r, nil)
    } }
    let mutable r = &Resolver { prefer_go: true, dial: fake.dial_context }
    let method_tests = ["CNAME", "Host", "IP", "IPAddr", "MX", "NS", "NetIP", "SRV", "TXT"]
    let query = function(t: string, mutable req: string) -> Error {
        when t is {
            "CNAME" => {
                let (_, err) = r.lookup_cname(context::background(), req)
                return err
            }
            "Host" => {
                let (_, err) = r.lookup_host(context::background(), req)
                return err
            }
            "IP" => {
                let (_, err) = r.lookup_ip(context::background(), "ip", req)
                return err
            }
            "IPAddr" => {
                let (_, err) = r.lookup_ip_addr(context::background(), req)
                return err
            }
            "MX" => {
                let (_, err) = r.lookup_mx(context::background(), req)
                return err
            }
            "NS" => {
                let (_, err) = r.lookup_ns(context::background(), req)
                return err
            }
            "NetIP" => {
                let (_, err) = r.lookup_net_ip(context::background(), "ip", req)
                return err
            }
            "SRV" => {
                const SERVICE = "service"
                const PROTO = "proto"
                req = req[SERVICE.length() + PROTO.length() + 4..]
                let (_, _, err) = r.lookup_srv(context::background(), SERVICE, PROTO, req)
                return err
            }
            "TXT" => {
                let (_, err) = r.lookup_txt(context::background(), req)
                return err
            }
        }
        panic("unknown query method")
    }
    for (i, v) in long_dns_names_tests {
        for test_name in method_tests {
            let err = query(test_name, v.req)
            if v.fail {
                if err == nil {
                    t.common.errorf("%v: Lookup%v: unexpected success", i, test_name)
                    break
                }
                let expected_err = DNSError { err: err_no_such_host.error(), name: v.req, is_not_found: true }
                let (dns_err, _) = errors::as_type<&DNSError>(err)
                if dns_err == nil or *dns_err != expected_err {
                    t.common.errorf("%v: Lookup%v: unexpected error: %v", i, test_name, err)
                }
                break
            }
            if err != nil {
                t.common.errorf("%v: Lookup%v: unexpected error: %v", i, test_name, err)
            }
        }
    }
}

export function test_dns_trust_ad(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        if q.questions[0].name.string() == "notrustad.go.dev." and q.header.authentic_data {
            t.common.error("unexpected AD bit")
        }
        if q.questions[0].name.string() == "trustad.go.dev." and not q.header.authentic_data {
            t.common.error("expected AD bit")
        }
        let mutable r = dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: dnsmessage::R_CODE_SUCCESS }, questions: q.questions }
        if q.questions[0].type == dnsmessage::TYPE_A {
            r.answers = [dnsmessage::Resource { header: dnsmessage::ResourceHeader {
                name: q.questions[0].name,
                type: dnsmessage::TYPE_A,
                class: dnsmessage::CLASS_INET,
                length: 4,
            }, body: &dnsmessage::AResource { a: test_addr } }]
        }
        return (r, nil)
    } }
    let mutable r = &Resolver { prefer_go: true, dial: fake.dial_context }
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    err = conf.write_and_update(["nameserver 127.0.0.1"])
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = r.lookup_ip_addr(context::background(), "notrustad.go.dev")
        if err != nil {
            t.common.errorf("lookup failed: %v", err)
        }
    }
    err = conf.write_and_update(["nameserver 127.0.0.1", "options trust-ad"])
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = r.lookup_ip_addr(context::background(), "trustad.go.dev")
        if err != nil {
            t.common.errorf("lookup failed: %v", err)
        }
    }
}

export function test_dns_config_no_reload(mutable t: &testing::T) {
    let mutable r = &Resolver { prefer_go: true, dial: function(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
        if address != "192.0.2.1:53" {
            return (nil, errors::new("configuration unexpectedly changed"))
        }
        return fake_dns_server_successful.dial_context(ctx, network, address)
    } }
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    err = conf.write_and_update_with_last_checked_time(["nameserver 192.0.2.1", "options no-reload"], time::now().add(-time::HOUR))
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = r.lookup_host(context::background(), "go.dev")
        if err != nil {
            t.common.fatal(err)
        }
    }
    err = conf.write(["nameserver 192.0.2.200"])
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = r.lookup_host(context::background(), "go.dev")
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_lookup_order_files_no_such_host(mutable t: &testing::T) {
    defer function(orig: string) {
        hosts_file_path = orig
    }(hosts_file_path)
    if runtime::GOOS != "openbsd" {
        defer set_system_nss(get_system_nss(), 0)
        set_system_nss(nss_str(t, "hosts: files"), time::HOUR)
    }
    let (mutable conf, mutable err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    let mutable resolv_conf = DnsConfig { servers: default_ns }
    if runtime::GOOS == "openbsd" {
        resolv_conf.err = os::err_not_exist
    }
    if not conf.force_update_conf(&resolv_conf, time::now().add(time::HOUR)) {
        t.common.fatal("failed to update resolv config")
    }
    let tmp_file = filepath::join(t.common.temp_dir(), "hosts")
    {
        let err = os::write_file(tmp_file, [], 0o660)
        if err != nil {
            t.common.fatal(err)
        }
    }
    hosts_file_path = tmp_file
    const TEST_NAME = "test.invalid"
    let (order, _) = system_conf().host_lookup_order(default_resolver, TEST_NAME)
    if order != HOST_LOOKUP_FILES {
        t.common.skipf("hostLookupOrder did not return hostLookupFiles")
    }
    let lookup_tests: [struct { name: string, lookup: (string) -> Error }] = [struct { name: string, lookup: (string) -> Error } { name: "Host", lookup: function(name: string) -> Error {
        (_, err) = default_resolver.lookup_host(context::background(), name)
        return err
    } }, struct { name: string, lookup: (string) -> Error } { name: "IP", lookup: function(name: string) -> Error {
        (_, err) = default_resolver.lookup_ip(context::background(), "ip", name)
        return err
    } }, struct { name: string, lookup: (string) -> Error } { name: "IPAddr", lookup: function(name: string) -> Error {
        (_, err) = default_resolver.lookup_ip_addr(context::background(), name)
        return err
    } }, struct { name: string, lookup: (string) -> Error } { name: "NetIP", lookup: function(name: string) -> Error {
        (_, err) = default_resolver.lookup_net_ip(context::background(), "ip", name)
        return err
    } }]
    for v in lookup_tests {
        let err = v.lookup(TEST_NAME)
        if err == nil {
            t.common.errorf("Lookup%v: unexpected success", v.name)
            continue
        }
        let expected_err = DNSError { err: err_no_such_host.error(), name: TEST_NAME, is_not_found: true }
        let (dns_err, _) = errors::as_type<&DNSError>(err)
        if dns_err == nil or *dns_err != expected_err {
            t.common.errorf("Lookup%v: unexpected error: %v", v.name, err)
        }
    }
}

export function test_extended_r_code(mutable t: &testing::T) {
    let fake = FakeDNSServer { rh: function(_: string, _: string, q: dnsmessage::Message, _: time::Time) -> (dnsmessage::Message, Error) {
        let fraud_success_code = dnsmessage::R_CODE_SUCCESS | (1 << 10)
        let mutable edns0_hdr = dnsmessage::ResourceHeader {}
        edns0_hdr.set_edns0(MAX_DNS_PACKET_SIZE, fraud_success_code, false)
        return (dnsmessage::Message { header: dnsmessage::Header { id: q.header.id, response: true, r_code: fraud_success_code }, questions: [q.questions[0]], additionals: [dnsmessage::Resource { header: edns0_hdr, body: &dnsmessage::OPTResource {} }] }, nil)
    } }
    let mutable r = &Resolver { prefer_go: true, dial: fake.dial_context }
    let (_, _, err) = r.try_one_name(context::background(), get_system_dns_config(), "go.dev.", dnsmessage::TYPE_A)
    {
        let (dns_err, ok) = errors::as_type<&DNSError>(err)
        if not ok or dns_err.err != err_server_misbehaving.error() {
            t.common.fatalf("r.tryOneName(): unexpected error: %v", err)
        }
    }
}

// This test makes sure that we always re-check the resolv.conf no matter
// the elapsed time in case the default nameservers are used.
export function test_empty_resolv_conf_replaced_with_conf_haing_nameservers(mutable t: &testing::T) {
    let (mutable conf, err) = new_resolv_conf_test()
    if err != nil {
        t.common.fatal(err)
    }
    defer conf.teardown()
    {
        let err = conf.write_and_update_with_last_checked_time(["# empty resolv.conf file"], time::now())
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not get_system_dns_config_named(conf.path).is_default_ns() {
        t.common.fatal("resolv.conf was not re-loaded")
    }
    {
        let err = conf.write_and_update_with_last_checked_time(["nameserver 192.0.2.1"], time::now())
        if err != nil {
            t.common.fatal(err)
        }
    }
    if get_system_dns_config_named(conf.path).is_default_ns() {
        t.common.fatal("resolv.conf was not re-loaded")
    }
}
