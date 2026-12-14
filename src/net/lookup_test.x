// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/lookup_test.go
module net

import context
import errors
import fmt
import internal.testenv
import net.netip
import reflect
import runtime
import slices
import strings
import sync
import sync.atomic
import testing
import time
import "golang.org/x/net/dns/dnsmessage"
import internal.singleflight

let mutable go_resolver = Resolver { prefer_go: true }

function has_suffix_fold(s: string, suffix: string) -> boolean {
    return strings::has_suffix(strings::to_lower(s), strings::to_lower(suffix))
}

function lookup_localhost(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
    when host is {
        "localhost" => {
            return ([IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }], nil)
        }
        _ => {
            return fn(ctx, network, host)
        }
    }
}

let lookup_google_srv_tests: [struct { service: string, proto: string, name: string, cname: string, target: string }] = [struct { service: string, proto: string, name: string, cname: string, target: string } {
    service: "ldap",
    proto: "tcp",
    name: "google.com",
    cname: "google.com.",
    target: "google.com.",
}, struct { service: string, proto: string, name: string, cname: string, target: string } {
    service: "ldap",
    proto: "tcp",
    name: "google.com.",
    cname: "google.com.",
    target: "google.com.",
}, struct { service: string, proto: string, name: string, cname: string, target: string } {
    service: "",
    proto: "",
    name: "_ldap._tcp.google.com",
    cname: "google.com.",
    target: "google.com.",
}, struct { service: string, proto: string, name: string, cname: string, target: string } {
    service: "",
    proto: "",
    name: "_ldap._tcp.google.com.",
    cname: "google.com.",
    target: "google.com.",
}]

let backoff_duration: [time::Duration; 3] = [time::SECOND, 5 * time::SECOND, 30 * time::SECOND]

export function test_lookup_google_srv(mutable t: &testing::T) {
    t.parallel()
    must_have_external_network(t)
    if runtime::GOOS == "ios" {
        t.common.skip("no resolv.conf on iOS")
    }
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    let mutable attempts = 0
    {
        let mutable i = 0
        while i < lookup_google_srv_tests.length() {
            let tt = lookup_google_srv_tests[i]
            let (cname, srvs, err) = lookup_srv(tt.service, tt.proto, tt.name)
            if err != nil {
                testenv::skip_flaky_net(t)
                if attempts < backoff_duration.length() {
                    let dur = backoff_duration[attempts]
                    t.common.logf("backoff %v after failure %v\n", dur, err)
                    time::sleep(dur)
                    attempts += 1
                    i -= 1
                    i += 1
                    continue
                }
                t.common.fatal(err)
            }
            if srvs.length() == 0 {
                t.common.error("got no record")
            }
            if not has_suffix_fold(cname, tt.cname) {
                t.common.errorf("got %s; want %s", cname, tt.cname)
            }
            for srv in srvs {
                if not has_suffix_fold(srv.target, tt.target) {
                    t.common.errorf("got %v; want a record containing %s", srv, tt.target)
                }
            }
            i += 1
        }
    }
}

let lookup_gmail_mx_tests: [struct { name: string, host: string }] = [struct { name: string, host: string } { name: "gmail.com", host: "google.com." }, struct { name: string, host: string } { name: "gmail.com.", host: "google.com." }]

export function test_lookup_gmail_mx(mutable t: &testing::T) {
    t.parallel()
    must_have_external_network(t)
    if runtime::GOOS == "ios" {
        t.common.skip("no resolv.conf on iOS")
    }
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    let mutable attempts = 0
    {
        let mutable i = 0
        while i < lookup_gmail_mx_tests.length() {
            let tt = lookup_gmail_mx_tests[i]
            let (mxs, err) = lookup_mx(tt.name)
            if err != nil {
                testenv::skip_flaky_net(t)
                if attempts < backoff_duration.length() {
                    let dur = backoff_duration[attempts]
                    t.common.logf("backoff %v after failure %v\n", dur, err)
                    time::sleep(dur)
                    attempts += 1
                    i -= 1
                    i += 1
                    continue
                }
                t.common.fatal(err)
            }
            if mxs.length() == 0 {
                t.common.error("got no record")
            }
            for mx in mxs {
                if not has_suffix_fold(mx.host, tt.host) {
                    t.common.errorf("got %v; want a record containing %s", mx, tt.host)
                }
            }
            i += 1
        }
    }
}

let lookup_gmail_ns_tests: [struct { name: string, host: string }] = [struct { name: string, host: string } { name: "gmail.com", host: "google.com." }, struct { name: string, host: string } { name: "gmail.com.", host: "google.com." }]

export function test_lookup_gmail_ns(mutable t: &testing::T) {
    t.parallel()
    must_have_external_network(t)
    if runtime::GOOS == "ios" {
        t.common.skip("no resolv.conf on iOS")
    }
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    let mutable attempts = 0
    {
        let mutable i = 0
        while i < lookup_gmail_ns_tests.length() {
            let tt = lookup_gmail_ns_tests[i]
            let (nss, err) = lookup_ns(tt.name)
            if err != nil {
                testenv::skip_flaky_net(t)
                if attempts < backoff_duration.length() {
                    let dur = backoff_duration[attempts]
                    t.common.logf("backoff %v after failure %v\n", dur, err)
                    time::sleep(dur)
                    attempts += 1
                    i -= 1
                    i += 1
                    continue
                }
                t.common.fatal(err)
            }
            if nss.length() == 0 {
                t.common.error("got no record")
            }
            for ns in nss {
                if not has_suffix_fold(ns.host, tt.host) {
                    t.common.errorf("got %v; want a record containing %s", ns, tt.host)
                }
            }
            i += 1
        }
    }
}

let lookup_gmail_txt_tests: [struct { name: string, txt: string, host: string }] = [struct { name: string, txt: string, host: string } { name: "gmail.com", txt: "spf", host: "google.com" }, struct { name: string, txt: string, host: string } { name: "gmail.com.", txt: "spf", host: "google.com" }]

export function test_lookup_gmail_txt(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping on plan9; see https://golang.org/issue/29722")
    }
    t.parallel()
    must_have_external_network(t)
    if runtime::GOOS == "ios" {
        t.common.skip("no resolv.conf on iOS")
    }
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    let mutable attempts = 0
    {
        let mutable i = 0
        while i < lookup_gmail_txt_tests.length() {
            let tt = lookup_gmail_txt_tests[i]
            let (txts, err) = lookup_txt(tt.name)
            if err != nil {
                testenv::skip_flaky_net(t)
                if attempts < backoff_duration.length() {
                    let dur = backoff_duration[attempts]
                    t.common.logf("backoff %v after failure %v\n", dur, err)
                    time::sleep(dur)
                    attempts += 1
                    i -= 1
                    i += 1
                    continue
                }
                t.common.fatal(err)
            }
            if txts.length() == 0 {
                t.common.error("got no record")
            }
            if not slices::contains_func(txts, function(txt: string) -> boolean {
                return strings::contains(txt, tt.txt) and (strings::has_suffix(txt, tt.host) or strings::has_suffix(txt, tt.host + "."))
            }) {
                t.common.errorf("got %v; want a record containing %s, %s", txts, tt.txt, tt.host)
            }
            i += 1
        }
    }
}

let lookup_google_public_dns_addr_tests = ["8.8.8.8", "8.8.4.4", "2001:4860:4860::8888", "2001:4860:4860::8844"]

export function test_lookup_google_public_dns_addr(mutable t: &testing::T) {
    must_have_external_network(t)
    if not supports_i_pv4() or not supports_i_pv6() or not (*test_i_pv4) or not (*test_i_pv6) {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    defer dns_wait_group.wait()
    for ip in lookup_google_public_dns_addr_tests {
        let (names, err) = lookup_addr(ip)
        if err != nil {
            t.common.fatal(err)
        }
        if names.length() == 0 {
            t.common.error("got no record")
        }
        for name in names {
            if not has_suffix_fold(name, ".google.com.") and not has_suffix_fold(name, ".google.") {
                t.common.errorf("got %q; want a record ending in .google.com. or .google.", name)
            }
        }
    }
}

export function test_lookup_i_pv6_link_local_addr(mutable t: &testing::T) {
    if not supports_i_pv6() or not (*test_i_pv6) {
        t.common.skip("IPv6 is required")
    }
    defer dns_wait_group.wait()
    let (addrs, err) = lookup_host("localhost")
    if err != nil {
        t.common.fatal(err)
    }
    if not slices::contains(addrs, "fe80::1%lo0") {
        t.common.skipf("not supported on %s", runtime::GOOS)
    }
    {
        let (_, err) = lookup_addr("fe80::1%lo0")
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_lookup_i_pv6_link_local_addr_with_zone(mutable t: &testing::T) {
    if not supports_i_pv6() or not (*test_i_pv6) {
        t.common.skip("IPv6 is required")
    }
    let (ipaddrs, mutable err) = default_resolver.lookup_ip_addr(context::background(), "fe80::1%lo0")
    if err != nil {
        t.common.error(err)
    }
    for addr in ipaddrs {
        {
            let e = "lo0"
            let a = addr.zone
            if e != a {
                t.common.errorf("wrong zone: want %q, got %q", e, a)
            }
        }
    }
    let mutable addrs: [string] = nil
    (addrs, err) = default_resolver.lookup_host(context::background(), "fe80::1%lo0")
    if err != nil {
        t.common.error(err)
    }
    for addr in addrs {
        {
            let e = "fe80::1%lo0"
            let a = addr
            if e != a {
                t.common.errorf("wrong host: want %q got %q", e, a)
            }
        }
    }
}

export function test_lookup_net_ip_preserves_zone(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    t.common.cleanup(function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    })
    defer dns_wait_group.wait()
    const NAME = "desktop.local"
    let want = netip::must_parse_addr("fe80::1%lo0")
    test_hook_lookup_ip = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        if host == NAME {
            return ([IPAddr { ip: want.as_slice(), zone: want.zone() }], nil)
        }
        return (nil, new_dns_error(err_no_such_host, host, ""))
    }
    let (ips, err) = default_resolver.lookup_net_ip(t.common.context(), "ip", NAME)
    if err != nil {
        t.common.fatalf("DefaultResolver.LookupNetIP() failed: %v", err)
    }
    if ips.length() == 0 {
        t.common.fatal("DefaultResolver.LookupNetIP() returned no IPs")
    }
    if ips[0] != want {
        t.common.errorf("DefaultResolver.LookupNetIP() = %v, want %v", ips[0], want)
    }
}

let lookup_cname_tests: [struct { name: string, cname: string }] = [
    struct { name: string, cname: string } { name: "www.golang.org", cname: "golang.org." },
    struct { name: string, cname: string } { name: "www.golang.org.", cname: "golang.org." },
    struct { name: string, cname: string } { name: "www.google.com", cname: "google.com." },
    struct { name: string, cname: string } { name: "google.com", cname: "google.com." },
    struct { name: string, cname: string } { name: "cname-to-txt.go4.org", cname: "test-txt-record.go4.org." }
]

export function test_lookup_cname(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    defer dns_wait_group.wait()
    let mutable attempts = 0
    {
        let mutable i = 0
        while i < lookup_cname_tests.length() {
            let tt = lookup_cname_tests[i]
            let (cname, err) = lookup_cname(tt.name)
            if err != nil {
                testenv::skip_flaky_net(t)
                if attempts < backoff_duration.length() {
                    let dur = backoff_duration[attempts]
                    t.common.logf("backoff %v after failure %v\n", dur, err)
                    time::sleep(dur)
                    attempts += 1
                    i -= 1
                    i += 1
                    continue
                }
                t.common.fatal(err)
            }
            if not has_suffix_fold(cname, tt.cname) {
                t.common.errorf("got %s; want a record containing %s", cname, tt.cname)
            }
            i += 1
        }
    }
}

let lookup_google_host_tests: [struct { name: string }] = [struct { name: string } { name: "google.com" }, struct { name: string } { name: "google.com." }]

export function test_lookup_google_host(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    defer dns_wait_group.wait()
    for tt in lookup_google_host_tests {
        let (addrs, err) = lookup_host(tt.name)
        if err != nil {
            t.common.fatal(err)
        }
        if addrs.length() == 0 {
            t.common.error("got no record")
        }
        for addr in addrs {
            if parse_ip(addr) == nil {
                t.common.errorf("got %q; want a literal IP address", addr)
            }
        }
    }
}

export function test_lookup_long_txt(mutable t: &testing::T) {
    testenv::skip_flaky(t, 22857)
    must_have_external_network(t)
    defer dns_wait_group.wait()
    let (txts, err) = lookup_txt("golang.rsc.io")
    if err != nil {
        t.common.fatal(err)
    }
    slices::sort(txts)
    let want = [strings::repeat("abcdefghijklmnopqrstuvwxyABCDEFGHJIKLMNOPQRSTUVWXY", 10), "gophers rule"]
    if not slices::equal(txts, want) {
        t.common.fatalf("LookupTXT golang.rsc.io incorrect\nhave %q\nwant %q", txts, want)
    }
}

let lookup_google_ip_tests: [struct { name: string }] = [struct { name: string } { name: "google.com" }, struct { name: string } { name: "google.com." }]

export function test_lookup_google_ip(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    defer dns_wait_group.wait()
    for tt in lookup_google_ip_tests {
        let (ips, err) = lookup_ip(tt.name)
        if err != nil {
            t.common.fatal(err)
        }
        if ips.length() == 0 {
            t.common.error("got no record")
        }
        for ip in ips {
            if ip.to4() == nil and ip.to16() == nil {
                t.common.errorf("got %v; want an IP address", ip)
            }
        }
    }
}

let rev_addr_tests: [struct { export addr: string, export reverse: string, export err_prefix: string }] = [
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1.2.3.4", reverse: "4.3.2.1.in-addr.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "245.110.36.114", reverse: "114.36.110.245.in-addr.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "::ffff:12.34.56.78", reverse: "78.56.34.12.in-addr.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "::1", reverse: "1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.ip6.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1::", reverse: "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.1.0.0.0.ip6.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1234:567::89a:bcde", reverse: "e.d.c.b.a.9.8.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.7.6.5.0.4.3.2.1.ip6.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1234:567:fefe:bcbc:adad:9e4a:89a:bcde", reverse: "e.d.c.b.a.9.8.0.a.4.e.9.d.a.d.a.c.b.c.b.e.f.e.f.7.6.5.0.4.3.2.1.ip6.arpa.", err_prefix: "" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1.2.3", reverse: "", err_prefix: "unrecognized address" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1.2.3.4.5", reverse: "", err_prefix: "unrecognized address" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1234:567:bcbca::89a:bcde", reverse: "", err_prefix: "unrecognized address" },
    struct { export addr: string, export reverse: string, export err_prefix: string } { addr: "1234:567::bcbc:adad::89a:bcde", reverse: "", err_prefix: "unrecognized address" }
]

export function test_reverse_address(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    for (i, tt) in rev_addr_tests {
        let (a, err) = reverseaddr(tt.addr)
        if tt.err_prefix.length() > 0 and err == nil {
            t.common.errorf("#%d: expected %q, got <nil> (error)", i, tt.err_prefix)
            continue
        }
        if tt.err_prefix.length() == 0 and err != nil {
            t.common.errorf("#%d: expected <nil>, got %q (error)", i, err)
        }
        if err != nil and (assert_as<&DNSError>(err)).err != tt.err_prefix {
            t.common.errorf("#%d: expected %q, got %q (mismatched error)", i, tt.err_prefix, (assert_as<&DNSError>(err)).err)
        }
        if a != tt.reverse {
            t.common.errorf("#%d: expected %q, got %q (reverse address)", i, tt.reverse, a)
        }
    }
}

export function test_dns_flood(mutable t: &testing::T) {
    if not (*test_dns_flood_inner) {
        t.common.skip("test disabled; use -dnsflood to enable")
    }
    defer dns_wait_group.wait()
    let mutable n = 5000
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        n = 500
    }
    const TIMEOUT = 3 * time::SECOND
    let (ctx_half_timeout, mutable cancel) = context::with_timeout(context::background(), TIMEOUT / 2)
    defer cancel()
    let mutable ctx_timeout: context::Context = nil
    (ctx_timeout, cancel) = context::with_timeout(context::background(), TIMEOUT)
    defer cancel()
    let c = Channel<Error>::new(2 * n)
    {
        let mutable i = 0
        while i < n {
            let name = fmt::sprintf("%d.net-test.golang.org", i)
            concurrently { function() {
                let (_, err) = default_resolver.lookup_ip_addr(ctx_half_timeout, name)
                c.send(err)
            }() }
            concurrently { function() {
                let (_, err) = default_resolver.lookup_ip_addr(ctx_timeout, name)
                c.send(err)
            }() }
            i += 1
        }
    }
    let mutable qstats = struct { succeeded: integer, failed: integer, timeout: integer, temporary: integer, other: integer, unknown: integer } {}
    let deadline = time::after(TIMEOUT + time::SECOND)
    {
        let mutable i = 0
        while i < 2 * n {
            wait race {
                deadline.receive() => {
                    t.common.fatal("deadline exceeded")
                }
                let err = c.receive() => {
                    when err is {
                        nil => {
                            qstats.succeeded += 1
                        }
                        ErrorValue as err => {
                            qstats.failed += 1
                            if err.timeout() {
                                qstats.timeout += 1
                            }
                            if err.temporary() {
                                qstats.temporary += 1
                            }
                            if not err.timeout() and not err.temporary() {
                                qstats.other += 1
                            }
                        }
                        _ => {
                            qstats.failed += 1
                            qstats.unknown += 1
                        }
                    }
                }
            }
            i += 1
        }
    }
    t.common.logf("%v succeeded, %v failed (%v timeout, %v temporary, %v other, %v unknown)", qstats.succeeded, qstats.failed, qstats.timeout, qstats.temporary, qstats.other, qstats.unknown)
}

export function test_lookup_dots_with_local_source(mutable t: &testing::T) {
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    must_have_external_network(t)
    defer dns_wait_group.wait()
    for (i, fn) in [force_go_dns, force_cgo_dns] {
        let fixup = fn()
        if fixup == nil {
            continue
        }
        let (names, err) = lookup_addr("127.0.0.1")
        fixup()
        if err != nil {
            t.common.logf("#%d: %v", i, err)
            continue
        }
        let mutable mode = "netgo"
        if i == 1 {
            mode = "netcgo"
        }
        label 'loop:
        for (i, name) in names {
            if strings::index(name, ".") == name.length() - 1 {
                for j in 0..<names.length() {
                    if j == i {
                        continue
                    }
                    if names[j] == name[..<name.length() - 1] {
                        continue 'loop
                    }
                }
                t.common.errorf("%s: got %s; want %s", mode, name, name[..<name.length() - 1])
            } else if strings::contains(name, ".") and not strings::has_suffix(name, ".") {
                t.common.errorf("%s: got %s; want name ending with trailing dot", mode, name)
            }
        }
    }
}

export function test_lookup_dots_with_remote_source(mutable t: &testing::T) {
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        testenv::skip_flaky(t, 27992)
    }
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    if not supports_i_pv4() or not (*test_i_pv4) {
        t.common.skip("IPv4 is required")
    }
    if runtime::GOOS == "ios" {
        t.common.skip("no resolv.conf on iOS")
    }
    defer dns_wait_group.wait()
    {
        let fixup = force_go_dns()
        if fixup != nil {
            test_dots(t, "go")
            fixup()
        }
    }
    {
        let fixup = force_cgo_dns()
        if fixup != nil {
            test_dots(t, "cgo")
            fixup()
        }
    }
}

function test_dots(mutable t: &testing::T, mode: string) {
    let (names, mutable err) = lookup_addr("8.8.8.8")
    if err != nil {
        t.common.errorf("LookupAddr(8.8.8.8): %v (mode=%v)", err, mode)
    } else {
        for name in names {
            if not has_suffix_fold(name, ".google.com.") and not has_suffix_fold(name, ".google.") {
                t.common.errorf("LookupAddr(8.8.8.8) = %v, want names ending in .google.com or .google with trailing dot (mode=%v)", names, mode)
                break
            }
        }
    }
    let mutable cname: string = ""
    (cname, err) = lookup_cname("www.mit.edu")
    if err != nil {
        t.common.errorf("LookupCNAME(www.mit.edu, mode=%v): %v", mode, err)
    } else if not strings::has_suffix(cname, ".") {
        t.common.errorf("LookupCNAME(www.mit.edu) = %v, want cname ending in . with trailing dot (mode=%v)", cname, mode)
    }
    let mutable mxs: [&MX] = nil
    (mxs, err) = lookup_mx("google.com")
    if err != nil {
        t.common.errorf("LookupMX(google.com): %v (mode=%v)", err, mode)
    } else {
        for mx in mxs {
            if not has_suffix_fold(mx.host, ".google.com.") {
                t.common.errorf("LookupMX(google.com) = %v, want names ending in .google.com. with trailing dot (mode=%v)", mx_string(mxs), mode)
                break
            }
        }
    }
    let mutable nss: [&NS] = nil
    (nss, err) = lookup_ns("google.com")
    if err != nil {
        t.common.errorf("LookupNS(google.com): %v (mode=%v)", err, mode)
    } else {
        for ns in nss {
            if not has_suffix_fold(ns.host, ".google.com.") {
                t.common.errorf("LookupNS(google.com) = %v, want names ending in .google.com. with trailing dot (mode=%v)", ns_string(nss), mode)
                break
            }
        }
    }
    let mutable srvs: [&SRV] = nil
    (cname, srvs, err) = lookup_srv("ldap", "tcp", "google.com")
    if err != nil {
        t.common.errorf("LookupSRV(ldap, tcp, google.com): %v (mode=%v)", err, mode)
    } else {
        if not has_suffix_fold(cname, ".google.com.") {
            t.common.errorf("LookupSRV(ldap, tcp, google.com) returned cname=%v, want name ending in .google.com. with trailing dot (mode=%v)", cname, mode)
        }
        for srv in srvs {
            if not has_suffix_fold(srv.target, ".google.com.") {
                t.common.errorf("LookupSRV(ldap, tcp, google.com) returned addrs=%v, want names ending in .google.com. with trailing dot (mode=%v)", srv_string(srvs), mode)
                break
            }
        }
    }
}

function mx_string(mxs: [&MX]) -> string {
    let mutable buf = strings::Builder {}
    let mutable sep = ""
    fmt::fprintf(&buf, "[")
    for mx in mxs {
        fmt::fprintf(&buf, "%s%s:%d", sep, mx.host, mx.pref)
        sep = " "
    }
    fmt::fprintf(&buf, "]")
    return buf.string()
}

function ns_string(nss: [&NS]) -> string {
    let mutable buf = strings::Builder {}
    let mutable sep = ""
    fmt::fprintf(&buf, "[")
    for ns in nss {
        fmt::fprintf(&buf, "%s%s", sep, ns.host)
        sep = " "
    }
    fmt::fprintf(&buf, "]")
    return buf.string()
}

function srv_string(srvs: [&SRV]) -> string {
    let mutable buf = strings::Builder {}
    let mutable sep = ""
    fmt::fprintf(&buf, "[")
    for srv in srvs {
        fmt::fprintf(&buf, "%s%s:%d:%d:%d", sep, srv.target, srv.port, srv.priority, srv.weight)
        sep = " "
    }
    fmt::fprintf(&buf, "]")
    return buf.string()
}

export function test_lookup_port(mutable t: &testing::T) {
    // See https://www.iana.org/assignments/service-names-port-numbers/service-names-port-numbers.xhtml
    // Please be careful about adding new test cases.
    // There are platforms which have incomplete mappings for
    // restricted resource access and security reasons.
    struct Test {
        network: string,
        name: string,
        port: integer,
        ok: boolean,
    }
    let mutable tests: [Test] = [
        Test { network: "tcp", name: "0", port: 0, ok: true },
        Test { network: "udp", name: "0", port: 0, ok: true },
        Test { network: "udp", name: "domain", port: 53, ok: true },
        Test { network: "--badnet--", name: "zzz", port: 0, ok: false },
        Test { network: "tcp", name: "--badport--", port: 0, ok: false },
        Test { network: "tcp", name: "-1", port: 0, ok: false },
        Test { network: "tcp", name: "65536", port: 0, ok: false },
        Test { network: "udp", name: "-1", port: 0, ok: false },
        Test { network: "udp", name: "65536", port: 0, ok: false },
        Test { network: "tcp", name: "123456789", port: 0, ok: false },
        Test { network: "tcp", name: "bad\x00port", port: 0, ok: false },
        Test { network: "tcp", name: "", port: 0, ok: true },
        Test { network: "tcp4", name: "", port: 0, ok: true },
        Test { network: "tcp6", name: "", port: 0, ok: true },
        Test { network: "udp", name: "", port: 0, ok: true },
        Test { network: "udp4", name: "", port: 0, ok: true },
        Test { network: "udp6", name: "", port: 0, ok: true }
    ]
    when runtime::GOOS is {
        "android" => {
            if NET_GO_BUILD_TAG {
                t.common.skipf("not supported on %s without cgo; see golang.org/issues/14576", runtime::GOOS)
            }
        }
        _ => {
            tests = tests.appending(Test { network: "tcp", name: "http", port: 80, ok: true })
        }
    }
    for tt in tests {
        let (port, err) = lookup_port(tt.network, tt.name)
        if port != tt.port or (err == nil) != tt.ok {
            t.common.errorf("LookupPort(%q, %q) = %d, %v; want %d, error=%t", tt.network, tt.name, port, err, tt.port, not tt.ok)
        }
        if err != nil {
            {
                let perr = parse_lookup_port_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
        }
    }
}

// Like TestLookupPort but with minimal tests that should always pass
// because the answers are baked-in to the net package.
export function test_lookup_port_minimal(mutable t: &testing::T) {
    struct Test {
        network: string,
        name: string,
        port: integer,
    }
    let tests: [Test] = [
        Test { network: "tcp", name: "http", port: 80 },
        Test { network: "tcp", name: "HTTP", port: 80 },
        Test { network: "tcp", name: "https", port: 443 },
        Test { network: "tcp", name: "ssh", port: 22 },
        Test { network: "tcp", name: "gopher", port: 70 },
        Test { network: "tcp4", name: "http", port: 80 },
        Test { network: "tcp6", name: "http", port: 80 }
    ]
    for tt in tests {
        let (port, err) = lookup_port(tt.network, tt.name)
        if port != tt.port or err != nil {
            t.common.errorf("LookupPort(%q, %q) = %d, %v; want %d, error=nil", tt.network, tt.name, port, err, tt.port)
        }
    }
}

export function test_lookup_protocol_minimal(mutable t: &testing::T) {
    struct Test {
        name: string,
        want: integer,
    }
    let tests: [Test] = [
        Test { name: "tcp", want: 6 }, Test { name: "TcP", want: 6 },
        Test { name: "icmp", want: 1 }, Test { name: "igmp", want: 2 },
        Test { name: "udp", want: 17 }, Test { name: "ipv6-icmp", want: 58 }
    ]
    for tt in tests {
        let (got, err) = lookup_protocol(context::background(), tt.name)
        if got != tt.want or err != nil {
            t.common.errorf("LookupProtocol(%q) = %d, %v; want %d, error=nil", tt.name, got, err, tt.want)
        }
    }
}

export function test_lookup_non_ldh(mutable t: &testing::T) {
    defer dns_wait_group.wait()
    {
        let fixup = force_go_dns()
        if fixup != nil {
            defer fixup()
        }
    }
    let (addrs, err) = lookup_host("!!!.###.bogus..domain.")
    if err == nil {
        t.common.fatalf("lookup succeeded: %v", addrs)
    }
    if not strings::has_suffix(err.error(), err_no_such_host.error()) {
        t.common.fatalf("lookup error = %v, want %v", err, err_no_such_host)
    }
    if not (assert_as<&DNSError>(err)).is_not_found {
        t.common.fatalf("lookup error = %v, want true", (assert_as<&DNSError>(err)).is_not_found)
    }
}

export function test_lookup_context_cancel(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        dns_wait_group.wait()
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    let (lookup_ctx, cancel_lookup) = context::with_cancel(context::background())
    let unblock_lookup = Channel<struct {}>::new()
    test_hook_lookup_ip = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        wait race {
            unblock_lookup.receive() => {
            }
            _ => {
                t.common.logf("starting concurrent LookupIPAddr")
                dns_wait_group.add(1)
                concurrently { function() {
                    defer dns_wait_group.done()
                    let (_, err) = default_resolver.lookup_ip_addr(context::background(), host)
                    if err != nil {
                        t.common.error(err)
                    }
                }() }
                time::sleep(1 * time::MILLISECOND)
            }
        }
        cancel_lookup()
        unblock_lookup.receive()
        {
            let err = ctx.err()
            if err != nil {
                t.common.logf("testHookLookupIP canceled")
                return (nil, err)
            }
        }
        t.common.logf("testHookLookupIP performing lookup")
        return fn(ctx, network, host)
    }
    let (_, err) = default_resolver.lookup_ip_addr(lookup_ctx, "google.com")
    {
        let (dns_err, ok) = try_as<&DNSError>(err)
        if not ok or dns_err.err != err_canceled.error() {
            t.common.errorf("unexpected error from canceled, blocked LookupIPAddr: %v", err)
        }
    }
    unblock_lookup.close()
}

// Issue 24330: treat the nil *Resolver like a zero value. Verify nothing
// crashes if nil is used.
export function test_nil_resolver_lookup(t: &testing::T) {
    must_have_external_network(t)
    let mutable r: &Resolver = nil
    let ctx = context::background()
    r.lookup_addr(ctx, "8.8.8.8")
    r.lookup_cname(ctx, "google.com")
    r.lookup_host(ctx, "google.com")
    r.lookup_ip_addr(ctx, "google.com")
    r.lookup_ip(ctx, "ip", "google.com")
    r.lookup_mx(ctx, "gmail.com")
    r.lookup_ns(ctx, "google.com")
    r.lookup_port(ctx, "tcp", "smtp")
    r.lookup_srv(ctx, "service", "proto", "name")
    r.lookup_txt(ctx, "gmail.com")
}

// test_lookup_host_cancel verifies that lookup works even after many
// canceled lookups (see golang.org/issue/24178 for details).
export function test_lookup_host_cancel(mutable t: &testing::T) {
    must_have_external_network(t)
    testenv::skip_flaky_net(t)
    t.parallel()
    const GOOGLE = "www.google.com"
    const INVALID_DOMAIN = "invalid.invalid"
    const N = 600
    let (_, mutable err) = lookup_host(GOOGLE)
    if err != nil {
        t.common.fatal(err)
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    {
        let mutable i = 0
        while i < N {
            let (addr, err) = default_resolver.lookup_host(ctx, INVALID_DOMAIN)
            if err == nil {
                t.common.fatalf("LookupHost(%q): returns %v, but should fail", INVALID_DOMAIN, addr)
            }
            time::sleep(time::MILLISECOND * 1)
            i += 1
        }
    }
    (_, err) = lookup_host(GOOGLE)
    if err != nil {
        t.common.fatal(err)
    }
}

struct LookupCustomResolver {
    export resolver: &Resolver,
    mu: sync::RWMutex,
    dialed: boolean,
}

export function (self_recv: LookupCustomResolver).lookup_addr(ctx: context::Context, addr: string) -> ([string], Error) {
    return self_recv.resolver.lookup_addr(ctx, addr)
}

export function (self_recv: LookupCustomResolver).lookup_cname(ctx: context::Context, host: string) -> (string, Error) {
    return self_recv.resolver.lookup_cname(ctx, host)
}

export function (self_recv: LookupCustomResolver).lookup_host(ctx: context::Context, host: string) -> ([string], Error) {
    return self_recv.resolver.lookup_host(ctx, host)
}

export function (self_recv: LookupCustomResolver).lookup_ip(ctx: context::Context, network: string, host: string) -> ([IP], Error) {
    return self_recv.resolver.lookup_ip(ctx, network, host)
}

export function (self_recv: LookupCustomResolver).lookup_ip_addr(ctx: context::Context, host: string) -> ([IPAddr], Error) {
    return self_recv.resolver.lookup_ip_addr(ctx, host)
}

export function (self_recv: LookupCustomResolver).lookup_mx(ctx: context::Context, name: string) -> ([&MX], Error) {
    return self_recv.resolver.lookup_mx(ctx, name)
}

export function (self_recv: LookupCustomResolver).lookup_ns(ctx: context::Context, name: string) -> ([&NS], Error) {
    return self_recv.resolver.lookup_ns(ctx, name)
}

export function (self_recv: LookupCustomResolver).lookup_net_ip(ctx: context::Context, network: string, host: string) -> ([netip::Addr], Error) {
    return self_recv.resolver.lookup_net_ip(ctx, network, host)
}

export function (self_recv: LookupCustomResolver).lookup_port(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    return self_recv.resolver.lookup_port(ctx, network, service)
}

export function (self_recv: LookupCustomResolver).lookup_srv(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    return self_recv.resolver.lookup_srv(ctx, service, proto, name)
}

export function (self_recv: LookupCustomResolver).lookup_txt(ctx: context::Context, name: string) -> ([string], Error) {
    return self_recv.resolver.lookup_txt(ctx, name)
}

function (self_recv: LookupCustomResolver).exchange(ctx: context::Context, server: string, q: dnsmessage::Question, timeout: time::Duration, use_tcp: boolean, ad: boolean) -> (dnsmessage::Parser, dnsmessage::Header, Error) {
    return self_recv.resolver.exchange(ctx, server, q, timeout, use_tcp, ad)
}

function (self_recv: LookupCustomResolver).get_lookup_group() -> &singleflight::Group {
    return self_recv.resolver.get_lookup_group()
}

function (self_recv: LookupCustomResolver).go_lookup_cname(ctx: context::Context, host: string, order: HostLookupOrder, conf: &DnsConfig) -> (string, Error) {
    return self_recv.resolver.go_lookup_cname(ctx, host, order, conf)
}

function (self_recv: LookupCustomResolver).go_lookup_host_order(ctx: context::Context, name: string, order: HostLookupOrder, conf: &DnsConfig) -> ([string], Error) {
    return self_recv.resolver.go_lookup_host_order(ctx, name, order, conf)
}

function (self_recv: LookupCustomResolver).go_lookup_ip(ctx: context::Context, network: string, host: string, order: HostLookupOrder, conf: &DnsConfig) -> ([IPAddr], Error) {
    return self_recv.resolver.go_lookup_ip(ctx, network, host, order, conf)
}

function (self_recv: LookupCustomResolver).go_lookup_ipcname_order(ctx: context::Context, network: string, name: string, order: HostLookupOrder, conf: &DnsConfig) -> ([IPAddr], dnsmessage::Name, Error) {
    return self_recv.resolver.go_lookup_ipcname_order(ctx, network, name, order, conf)
}

function (self_recv: LookupCustomResolver).go_lookup_mx(ctx: context::Context, name: string) -> ([&MX], Error) {
    return self_recv.resolver.go_lookup_mx(ctx, name)
}

function (self_recv: LookupCustomResolver).go_lookup_ns(ctx: context::Context, name: string) -> ([&NS], Error) {
    return self_recv.resolver.go_lookup_ns(ctx, name)
}

function (self_recv: LookupCustomResolver).go_lookup_ptr(ctx: context::Context, addr: string, order: HostLookupOrder, conf: &DnsConfig) -> ([string], Error) {
    return self_recv.resolver.go_lookup_ptr(ctx, addr, order, conf)
}

function (self_recv: LookupCustomResolver).go_lookup_srv(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    return self_recv.resolver.go_lookup_srv(ctx, service, proto, name)
}

function (self_recv: LookupCustomResolver).go_lookup_txt(ctx: context::Context, name: string) -> ([string], Error) {
    return self_recv.resolver.go_lookup_txt(ctx, name)
}

function (self_recv: LookupCustomResolver).internet_addr_list(ctx: context::Context, net: string, addr: string) -> (AddrList, Error) {
    return self_recv.resolver.internet_addr_list(ctx, net, addr)
}

function (self_recv: LookupCustomResolver).lookup(ctx: context::Context, name: string, qtype: dnsmessage::Type, conf: &DnsConfig) -> (dnsmessage::Parser, string, Error) {
    return self_recv.resolver.lookup(ctx, name, qtype, conf)
}

function (self_recv: LookupCustomResolver).lookup_addr_inner(ctx: context::Context, addr: string) -> ([string], Error) {
    return self_recv.resolver.lookup_addr_inner(ctx, addr)
}

function (self_recv: LookupCustomResolver).lookup_cname_inner(ctx: context::Context, name: string) -> (string, Error) {
    return self_recv.resolver.lookup_cname_inner(ctx, name)
}

function (self_recv: LookupCustomResolver).lookup_host_inner(ctx: context::Context, host: string) -> ([string], Error) {
    return self_recv.resolver.lookup_host_inner(ctx, host)
}

function (self_recv: LookupCustomResolver).lookup_ip_inner(ctx: context::Context, network: string, host: string) -> ([IPAddr], Error) {
    return self_recv.resolver.lookup_ip_inner(ctx, network, host)
}

function (self_recv: LookupCustomResolver).lookup_ip_addr_inner(ctx: context::Context, network: string, host: string) -> ([IPAddr], Error) {
    return self_recv.resolver.lookup_ip_addr_inner(ctx, network, host)
}

function (self_recv: LookupCustomResolver).lookup_ip_addr_list(ctx: context::Context, network: string, host: string) -> (AddrList, Error) {
    return self_recv.resolver.lookup_ip_addr_list(ctx, network, host)
}

function (self_recv: LookupCustomResolver).lookup_mx_inner(ctx: context::Context, name: string) -> ([&MX], Error) {
    return self_recv.resolver.lookup_mx_inner(ctx, name)
}

function (self_recv: LookupCustomResolver).lookup_ns_inner(ctx: context::Context, name: string) -> ([&NS], Error) {
    return self_recv.resolver.lookup_ns_inner(ctx, name)
}

function (self_recv: LookupCustomResolver).lookup_port_inner(ctx: context::Context, network: string, service: string) -> (integer, Error) {
    return self_recv.resolver.lookup_port_inner(ctx, network, service)
}

function (self_recv: LookupCustomResolver).lookup_srv_inner(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    return self_recv.resolver.lookup_srv_inner(ctx, service, proto, name)
}

function (self_recv: LookupCustomResolver).lookup_txt_inner(ctx: context::Context, name: string) -> ([string], Error) {
    return self_recv.resolver.lookup_txt_inner(ctx, name)
}

function (self_recv: LookupCustomResolver).prefer_go() -> boolean {
    return self_recv.resolver.prefer_go()
}

function (self_recv: LookupCustomResolver).resolve_addr_list(ctx: context::Context, op: string, network: string, addr: string, hint: Addr) -> (AddrList, Error) {
    return self_recv.resolver.resolve_addr_list(ctx, op, network, addr, hint)
}

function (self_recv: LookupCustomResolver).strict_errors() -> boolean {
    return self_recv.resolver.strict_errors()
}

function (self_recv: LookupCustomResolver).try_one_name(ctx: context::Context, cfg: &DnsConfig, name: string, qtype: dnsmessage::Type) -> (dnsmessage::Parser, string, Error) {
    return self_recv.resolver.try_one_name(ctx, cfg, name, qtype)
}

function (mutable lcr: &LookupCustomResolver).dial() -> (context::Context, string, string) -> (Conn, Error) {
    return function(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
        lcr.mu.lock()
        lcr.dialed = true
        lcr.mu.unlock()
        return dial(network, address)
    }
}

// test_concurrent_prefer_go_resolvers_dial tests that multiple resolvers with the
// PreferGo option used concurrently are all dialed properly.
export function test_concurrent_prefer_go_resolvers_dial(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("skip on %v", runtime::GOOS)
        }
    }
    testenv::must_have_external_network(t)
    testenv::skip_flaky_net(t)
    defer dns_wait_group.wait()
    let mutable resolvers = ([&LookupCustomResolver])::with_length(2)
    for i in 0..<resolvers.length() {
        let mutable cs = LookupCustomResolver { resolver: &Resolver { prefer_go: true } }
        cs.resolver.dial = cs.dial()
        resolvers[i] = &cs
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(resolvers.length())
    for (i, resolver) in resolvers {
        concurrently { function(mutable r: &Resolver, index: integer) {
            defer wg.done()
            let (_, err) = r.lookup_ip_addr(context::background(), "google.com")
            if err != nil {
                t.common.errorf("lookup failed for resolver %d: %q", index, err)
            }
        }(resolver.resolver, i) }
    }
    wg.wait()
    if t.common.failed() {
        t.common.fail_now()
    }
    for (i, resolver) in resolvers {
        if not resolver.dialed {
            t.common.errorf("custom resolver %d not dialed during lookup", i)
        }
    }
}

let ip_version_tests: [struct { network: string, version: byte }] = [
    struct { network: string, version: byte } { network: "tcp", version: 0 },
    struct { network: string, version: byte } { network: "tcp4", version: '4' },
    struct { network: string, version: byte } { network: "tcp6", version: '6' },
    struct { network: string, version: byte } { network: "udp", version: 0 },
    struct { network: string, version: byte } { network: "udp4", version: '4' },
    struct { network: string, version: byte } { network: "udp6", version: '6' },
    struct { network: string, version: byte } { network: "ip", version: 0 },
    struct { network: string, version: byte } { network: "ip4", version: '4' },
    struct { network: string, version: byte } { network: "ip6", version: '6' },
    struct { network: string, version: byte } { network: "ip7", version: 0 },
    struct { network: string, version: byte } { network: "", version: 0 }
]

export function test_ip_version(mutable t: &testing::T) {
    for tt in ip_version_tests {
        {
            let version = ip_version(tt.network)
            if version != tt.version {
                t.common.errorf("Family for: %s. Expected: %s, Got: %s", tt.network, tt.version as string, version as string)
            }
        }
    }
}

// Issue 28600: The context that is used to lookup ips should always
// preserve the values from the context that was passed into LookupIPAddr.
export function test_lookup_ip_addr_preserves_context_values(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    let key_values: [struct { key: any, value: any }] = [struct { key: any, value: any } { key: "key-1", value: 12 }, struct { key: any, value: any } { key: 384, value: "value2" }, struct { key: any, value: any } { key: &float::zero(), value: 137 }]
    let mutable ctx = context::background()
    for kv in key_values {
        ctx = context::with_value(ctx, kv.key, kv.value)
    }
    let want_i_ps: [IPAddr] = [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }]
    let check_ctx_values = function(ctx_: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        for kv in key_values {
            let g = ctx_.value(kv.key)
            let w = kv.value
            if not reflect::deep_equal(g, w) {
                t.common.errorf("Value lookup:\n\tGot:  %v\n\tWant: %v", g, w)
            }
        }
        return (want_i_ps, nil)
    }
    test_hook_lookup_ip = check_ctx_values
    let resolvers: [&Resolver] = [nil, &Resolver {}]
    for (i, resolver) in resolvers {
        let (got_i_ps, err) = resolver.lookup_ip_addr(ctx, "golang.org")
        if err != nil {
            t.common.errorf("Resolver #%d: unexpected error: %v", i, err)
        }
        if not reflect::deep_equal(got_i_ps, want_i_ps) {
            t.common.errorf("#%d: mismatched IPAddr results\n\tGot: %v\n\tWant: %v", i, got_i_ps, want_i_ps)
        }
    }
}

// Issue 30521: The lookup group should call the resolver for each network.
export function test_lookup_ip_addr_concurrent_calls_for_networks(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    let queries: [[string]] = [
        ["udp", "golang.org"], ["udp4", "golang.org"], ["udp6", "golang.org"],
        ["udp", "golang.org"], ["udp", "golang.org"]
    ]
    let results = {
        ["udp", "golang.org"]: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }],
        ["udp4", "golang.org"]: [IPAddr { ip: i_pv4(127, 0, 0, 1) }],
        ["udp6", "golang.org"]: [IPAddr { ip: i_pv6loopback }],
    }
    let mutable calls = 0 as int32
    let wait_ch = Channel<struct {}>::new()
    test_hook_lookup_ip = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        if atomic::add_int32(&calls, 1) == results.length() as int32 {
            wait_ch.close()
        }
        wait race {
            wait_ch.receive() => {
            }
            ctx.done().receive() => {
                return (nil, ctx.err())
            }
        }
        return (results[[network, host]], nil)
    }
    let (ctx, cancel) = context::with_timeout(context::background(), 10 * time::SECOND)
    defer cancel()
    let mutable wg = sync::WaitGroup {}
    for q in queries {
        let network = q[0]
        let host = q[1]
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let (got_i_ps, err) = default_resolver.lookup_ip_addr_inner(ctx, network, host)
            if err != nil {
                t.common.errorf("lookupIPAddr(%v, %v): unexpected error: %v", network, host, err)
            }
            let want_i_ps = results[[network, host]]
            if not reflect::deep_equal(got_i_ps, want_i_ps) {
                t.common.errorf("lookupIPAddr(%v, %v): mismatched IPAddr results\n\tGot: %v\n\tWant: %v", network, host, got_i_ps, want_i_ps)
            }
        }() }
    }
    wg.wait()
}

// Issue 53995: Resolver.LookupIP should return error for empty host name.
export function test_resolver_lookup_ip_with_empty_host(mutable t: &testing::T) {
    let (_, err) = default_resolver.lookup_ip(context::background(), "ip", "")
    if err == nil {
        t.common.fatal("DefaultResolver.LookupIP for empty host success, want no host error")
    }
    if not strings::has_suffix(err.error(), err_no_such_host.error()) {
        t.common.fatalf("lookup error = %v, want %v", err, err_no_such_host)
    }
}

export function test_with_unexpired_values_preserved(mutable t: &testing::T) {
    let (mutable ctx, cancel) = context::with_cancel(context::background())
    let key = "key-1"
    let value = 2
    ctx = context::with_value(ctx, key, value)
    ctx = with_unexpired_values_preserved(ctx)
    {
        let g = ctx.value(key)
        let w = value
        if g != w {
            t.common.errorf("Lookup before expiry: Got %v Want %v", g, w)
        }
    }
    cancel()
    {
        let g = ctx.value(key)
        if g != nil {
            t.common.errorf("Lookup after expiry: Got %v want nil", g)
        }
    }
}

// Issue 31597: don't panic on null byte in name
export function test_lookup_null_byte(t: &testing::T) {
    testenv::must_have_external_network(t)
    testenv::skip_flaky_net(t)
    lookup_host("foo\x00bar")
}

export function test_resolver_lookup_ip(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let v4_ok = supports_i_pv4() and *test_i_pv4
    let v6_ok = supports_i_pv6() and *test_i_pv6
    defer dns_wait_group.wait()
    for impl in [struct { name: string, fn: () -> () -> unit } { name: "go", fn: force_go_dns }, struct { name: string, fn: () -> () -> unit } { name: "cgo", fn: force_cgo_dns }] {
        t.run("implementation: " + impl.name, function(mutable t: &testing::T) {
            let fixup = impl.fn()
            if fixup == nil {
                t.common.skip("not supported")
            }
            defer fixup()
            for network in ["ip", "ip4", "ip6"] {
                t.run("network: " + network, function(mutable t: &testing::T) {
                    when {
                        network == "ip4" and not v4_ok => {
                            t.common.skip("IPv4 is not supported")
                        }
                        network == "ip6" and not v6_ok => {
                            t.common.skip("IPv6 is not supported")
                        }
                    }
                    // google.com has both A and AAAA records.
                    const HOST = "google.com"
                    let (ips, err) = default_resolver.lookup_ip(context::background(), network, HOST)
                    if err != nil {
                        testenv::skip_flaky_net(t)
                        t.common.fatalf("DefaultResolver.LookupIP(%q, %q): failed with unexpected error: %v", network, HOST, err)
                    }
                    let mutable v4_addrs: [netip::Addr] = nil
                    let mutable v6_addrs: [netip::Addr] = nil
                    for ip in ips {
                        {
                            let (addr, ok) = netip::addr_from_slice(ip)
                            if ok {
                                if addr.is4() {
                                    v4_addrs = v4_addrs.appending(addr)
                                } else {
                                    v6_addrs = v6_addrs.appending(addr)
                                }
                            } else {
                                t.common.fatalf("IP=%q is neither IPv4 nor IPv6", ip)
                            }
                        }
                    }
                    if network == "ip4" or (network == "ip" and v4_ok) {
                        if v4_addrs.length() == 0 {
                            t.common.errorf("DefaultResolver.LookupIP(%q, %q): no IPv4 addresses", network, HOST)
                        }
                    }
                    if network == "ip6" or (network == "ip" and v6_ok) {
                        if v6_addrs.length() == 0 {
                            t.common.errorf("DefaultResolver.LookupIP(%q, %q): no IPv6 addresses", network, HOST)
                        }
                    }
                    if network == "ip6" and v4_addrs.length() > 0 {
                        t.common.errorf("DefaultResolver.LookupIP(%q, %q): unexpected IPv4 addresses: %v", network, HOST, v4_addrs)
                    }
                    if network == "ip4" and v6_addrs.length() > 0 {
                        t.common.errorf("DefaultResolver.LookupIP(%q, %q): unexpected IPv6 or IPv4-mapped IPv6 addresses: %v", network, HOST, v6_addrs)
                    }
                })
            }
        })
    }
}

// A context timeout should still return a DNSError.
export function test_dns_timeout(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    defer dns_wait_group.wait()
    let mutable timeout_hook_go = Channel<boolean>::new(1)
    let timeout_hook = function(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
        timeout_hook_go.receive()
        return (nil, context::deadline_exceeded)
    }
    test_hook_lookup_ip = timeout_hook
    let check_err = function(err: Error) {
        t.common.helper()
        if err == nil {
            t.common.error("expected an error")
        } else {
            {
                let (mutable dnserr, ok) = try_as<&DNSError>(err)
                if not ok {
                    t.common.errorf("got error type %T, want %T", err, nil as &DNSError)
                } else if not dnserr.is_timeout {
                    t.common.errorf("got error %#v, want IsTimeout == true", dnserr)
                } else {
                    {
                        let is_timeout = dnserr.timeout()
                        if not is_timeout {
                            t.common.errorf("got err.Timeout() == %t, want true", is_timeout)
                        }
                    }
                }
            }
        }
    }
    timeout_hook_go.send(true)
    let (_, err) = lookup_ip("golang.org")
    check_err(err)
    let mutable err1: Error = nil
    let mutable err2: Error = nil
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
        defer wg.done()
        (_, err1) = lookup_ip("golang1.org")
    }() }
    concurrently { function() {
        defer wg.done()
        (_, err2) = lookup_ip("golang1.org")
    }() }
    timeout_hook_go.close()
    wg.wait()
    check_err(err1)
    check_err(err2)
    timeout_hook_go = Channel<boolean>::new()
    let (ctx, cancel) = context::with_timeout(context::background(), time::NANOSECOND)
    wg.add(2)
    concurrently { function() {
        defer wg.done()
        (_, err1) = default_resolver.lookup_ip_addr(ctx, "golang2.org")
    }() }
    concurrently { function() {
        defer wg.done()
        (_, err2) = default_resolver.lookup_ip_addr(ctx, "golang2.org")
    }() }
    time::sleep(10 * time::NANOSECOND)
    timeout_hook_go.close()
    wg.wait()
    check_err(err1)
    check_err(err2)
    cancel()
}

export function test_lookup_no_data(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.common.skip("not supported on plan9")
    }
    must_have_external_network(t)
    test_lookup_no_data_inner(t, "default resolver")
    function() {
        defer force_go_dns()()
        test_lookup_no_data_inner(t, "forced go resolver")
    }()
    function() {
        defer force_cgo_dns()()
        test_lookup_no_data_inner(t, "forced cgo resolver")
    }()
}

function test_lookup_no_data_inner(mutable t: &testing::T, prefix: string) {
    let mutable attempts = 0
    loop {
        let (_, err) = lookup_host("golang.rsc.io.")
        if err == nil {
            t.common.errorf("%v: unexpected success", prefix)
            return
        }
        let (dns_err, ok) = errors::as_type<&DNSError>(err)
        if ok {
            let mutable succeeded = true
            if not dns_err.is_not_found {
                succeeded = false
                t.common.logf("%v: IsNotFound is set to false", prefix)
            }
            if dns_err.err != err_no_such_host.error() {
                succeeded = false
                t.common.logf("%v: error message is not equal to: %v", prefix, err_no_such_host.error())
            }
            if succeeded {
                return
            }
        }
        testenv::skip_flaky_net(t)
        if attempts < backoff_duration.length() {
            let dur = backoff_duration[attempts]
            t.common.logf("%v: backoff %v after failure %v\n", prefix, dur, err)
            time::sleep(dur)
            attempts += 1
            continue
        }
        t.common.errorf("%v: unexpected error: %v", prefix, err)
        return
    }
}

export function test_lookup_port_not_found(t: &testing::T) {
    all_resolvers(t, function(mutable t: &testing::T) {
        let (_, err) = lookup_port("udp", "_-unknown-service-")
        {
            let (dns_err, ok) = errors::as_type<&DNSError>(err)
            if not ok or not dns_err.is_not_found {
                t.common.fatalf("unexpected error: %v", err)
            }
        }
    })
}

// submissions service is only available through a tcp network, see:
// https://www.iana.org/assignments/service-names-port-numbers/service-names-port-numbers.xhtml?search=submissions
let tcp_only_service = function() -> string {
    if runtime::GOOS == "plan9" {
        return "https"
    }
    return "submissions"
}()

export function test_lookup_port_different_network(t: &testing::T) {
    all_resolvers(t, function(mutable t: &testing::T) {
        let (_, err) = lookup_port("udp", tcp_only_service)
        {
            let (dns_err, ok) = errors::as_type<&DNSError>(err)
            if not ok or not dns_err.is_not_found {
                t.common.fatalf("unexpected error: %v", err)
            }
        }
    })
}

export function test_lookup_port_empty_network_string(t: &testing::T) {
    all_resolvers(t, function(mutable t: &testing::T) {
        let (_, err) = lookup_port("", tcp_only_service)
        if err != nil {
            t.common.fatalf("unexpected error: %v", err)
        }
    })
}

export function test_lookup_port_ip_network_string(t: &testing::T) {
    all_resolvers(t, function(mutable t: &testing::T) {
        let (_, err) = lookup_port("ip", tcp_only_service)
        if err != nil {
            t.common.fatalf("unexpected error: %v", err)
        }
    })
}

export function test_lookup_no_such_host(mutable t: &testing::T) {
    must_have_external_network(t)
    const TEST_NXDOMAIN = "invalid.invalid."
    const TEST_NODATA = "_ldap._tcp.google.com."
    let tests: [struct { name: string, query: () -> Error }] = [struct { name: string, query: () -> Error } { name: "LookupCNAME NXDOMAIN", query: function() -> Error {
        let (_, err) = lookup_cname(TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupHost NXDOMAIN", query: function() -> Error {
        let (_, err) = lookup_host(TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupHost NODATA", query: function() -> Error {
        let (_, err) = lookup_host(TEST_NODATA)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupMX NXDOMAIN", query: function() -> Error {
        let (_, err) = lookup_mx(TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupMX NODATA", query: function() -> Error {
        let (_, err) = lookup_mx(TEST_NODATA)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupNS NXDOMAIN", query: function() -> Error {
        let (_, err) = lookup_ns(TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupNS NODATA", query: function() -> Error {
        let (_, err) = lookup_ns(TEST_NODATA)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupSRV NXDOMAIN", query: function() -> Error {
        let (_, _, err) = lookup_srv("unknown", "tcp", TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupTXT NXDOMAIN", query: function() -> Error {
        let (_, err) = lookup_txt(TEST_NXDOMAIN)
        return err
    } }, struct { name: string, query: () -> Error } { name: "LookupTXT NODATA", query: function() -> Error {
        let (_, err) = lookup_txt(TEST_NODATA)
        return err
    } }]
    for v in tests {
        t.run(v.name, function(t: &testing::T) {
            all_resolvers(t, function(mutable t: &testing::T) {
                let mutable attempts = 0
                loop {
                    let err = v.query()
                    if err == nil {
                        t.common.errorf("unexpected success")
                        return
                    }
                    {
                        let (dns_err, ok) = try_as<&DNSError>(err)
                        if ok {
                            let mutable succeeded = true
                            if not dns_err.is_not_found {
                                succeeded = false
                                t.common.log("IsNotFound is set to false")
                            }
                            if dns_err.err != err_no_such_host.error() {
                                succeeded = false
                                t.common.logf("error message is not equal to: %v", err_no_such_host.error())
                            }
                            if succeeded {
                                return
                            }
                        }
                    }
                    testenv::skip_flaky_net(t)
                    if attempts < backoff_duration.length() {
                        let dur = backoff_duration[attempts]
                        t.common.logf("backoff %v after failure %v\n", dur, err)
                        time::sleep(dur)
                        attempts += 1
                        continue
                    }
                    t.common.errorf("unexpected error: %v", err)
                    return
                }
            })
        })
    }
}

export function test_dns_error_unwrap(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping on plan9")
    }
    let mutable r_deadline_excceeded = &Resolver { prefer_go: true, dial: function(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
        return (nil, context::deadline_exceeded)
    } }
    let mutable r_cancelled = &Resolver { prefer_go: true, dial: function(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
        return (nil, context::canceled)
    } }
    let (_, mutable err) = r_deadline_excceeded.lookup_host(context::background(), "test.go.dev")
    if not errors::is(err, context::deadline_exceeded) {
        t.common.errorf("errors.Is(err, context.DeadlineExceeded) = false; want = true")
    }
    (_, err) = r_cancelled.lookup_host(context::background(), "test.go.dev")
    if not errors::is(err, context::canceled) {
        t.common.errorf("errors.Is(err, context.Canceled) = false; want = true")
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    (_, err) = go_resolver.lookup_host(ctx, "text.go.dev")
    if not errors::is(err, context::canceled) {
        t.common.errorf("errors.Is(err, context.Canceled) = false; want = true")
    }
}
