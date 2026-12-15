// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/lookup_windows_test.x
module net

import cmp
import context
import encoding.json
import errors
import fmt
import internal.testenv
import os.exec
import reflect
import regexp
import slices
import strings
import syscall
import testing

let nslookup_test_servers = ["mail.golang.com", "gmail.com"]

let lookup_test_i_ps = ["8.8.8.8", "1.1.1.1"]

function to_json(v: any) -> string {
    let (data, _) = json::marshal(v)
    return data as string
}

function test_lookup(mutable t: &testing::T, fn: (&testing::T, &Resolver, string) -> unit) {
    for def in (([boolean]) { true, false }) {
        for server in nslookup_test_servers {
            let mutable name: string = ""
            if def {
                name = "default/"
            } else {
                name = "go/"
            }
            t.run(name + server, function(mutable t: &testing::T) {
                t.parallel()
                let mutable r = default_resolver
                if not def {
                    r = &Resolver { prefer_go: true }
                }
                fn(t, r, server)
            })
        }
    }
}

export function test_ns_lookup_mx(t: &testing::T) {
    testenv::must_have_external_network(t)
    test_lookup(t, function(mutable t: &testing::T, mutable r: &Resolver, server: string) {
        let (mx, mutable err) = r.lookup_mx(context::background(), server)
        if err != nil {
            t.fatal(err)
        }
        if mx.length() == 0 {
            t.fatal("no results")
        }
        let (expected, _re_0_1) = nslookup_mx(server)
        err = _re_0_1
        if err != nil {
            t.skipf("skipping failed nslookup %s test: %s", server, err)
        }
        let by_pref_and_host = function(a: &MX, b: &MX) -> integer {
            {
                let r = cmp::compare(a.pref, b.pref)
                if r != 0 {
                    return r
                }
            }
            return strings::compare(a.host, b.host)
        }
        slices::sort_func(expected, by_pref_and_host)
        slices::sort_func(mx, by_pref_and_host)
        if not reflect::deep_equal(expected, mx) {
            t.errorf("different results %s:\texp:%v\tgot:%v", server, to_json(expected), to_json(mx))
        }
    })
}

export function test_ns_lookup_cname(t: &testing::T) {
    testenv::must_have_external_network(t)
    if has_fake_dns_environment() {
        t.skip("skipping: local DNS environment resolves reserved names to benchmark addresses")
        return
    }
    test_lookup(t, function(mutable t: &testing::T, mutable r: &Resolver, server: string) {
        let (cname, mutable err) = r.lookup_cname(context::background(), server)
        if err != nil {
            t.fatalf("failed %s: %s", server, err)
        }
        if cname == "" {
            t.fatalf("no result %s", server)
        }
        let (expected, _re_1_1) = nslookup_cname(server)
        err = _re_1_1
        if err != nil {
            t.skipf("skipping failed nslookup %s test: %s", server, err)
        }
        if expected != cname {
            t.errorf("different results %s:\texp:%v\tgot:%v", server, expected, cname)
        }
    })
}

export function test_ns_lookup_ns(t: &testing::T) {
    testenv::must_have_external_network(t)
    test_lookup(t, function(mutable t: &testing::T, mutable r: &Resolver, server: string) {
        let (ns, mutable err) = r.lookup_ns(context::background(), server)
        if err != nil {
            t.fatalf("failed %s: %s", server, err)
        }
        if ns.length() == 0 {
            t.fatal("no results")
        }
        let (expected, _re_2_1) = nslookup_ns(server)
        err = _re_2_1
        if err != nil {
            t.skipf("skipping failed nslookup %s test: %s", server, err)
        }
        let by_host = function(a: &NS, b: &NS) -> integer {
            return strings::compare(a.host, b.host)
        }
        slices::sort_func(expected, by_host)
        slices::sort_func(ns, by_host)
        if not reflect::deep_equal(expected, ns) {
            t.errorf("different results %s:\texp:%v\tgot:%v", to_json(server), to_json(expected), ns)
        }
    })
}

export function test_ns_lookup_txt(t: &testing::T) {
    testenv::must_have_external_network(t)
    test_lookup(t, function(mutable t: &testing::T, mutable r: &Resolver, server: string) {
        let (txt, mutable err) = r.lookup_txt(context::background(), server)
        if err != nil {
            t.fatalf("failed %s: %s", server, err)
        }
        if txt.length() == 0 {
            t.fatalf("no results")
        }
        let (expected, _re_3_1) = nslookup_txt(server)
        err = _re_3_1
        if err != nil {
            t.skipf("skipping failed nslookup %s test: %s", server, err)
        }
        slices::sort(expected)
        slices::sort(txt)
        if not slices::equal(expected, txt) {
            t.errorf("different results %s:\texp:%v\tgot:%v", server, to_json(expected), to_json(txt))
        }
    })
}

export function test_lookup_local_ptr(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let (addr, mutable err) = local_ip()
    if err != nil {
        t.errorf("failed to get local ip: %s", err)
    }
    let (names, _re_4_1) = lookup_addr(addr.string())
    err = _re_4_1
    if err != nil {
        t.errorf("failed %s: %s", addr, err)
    }
    if names.length() == 0 {
        t.errorf("no results")
    }
    let (expected, _re_5_1) = lookup_ptr(addr.string())
    err = _re_5_1
    if err != nil {
        t.skipf("skipping failed lookup %s test: %s", addr.string(), err)
    }
    slices::sort(expected)
    slices::sort(names)
    if not slices::equal(expected, names) {
        t.errorf("different results %s:\texp:%v\tgot:%v", addr, to_json(expected), to_json(names))
    }
}

export function test_lookup_ptr(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    for addr in lookup_test_i_ps {
        let (names, mutable err) = lookup_addr(addr)
        if err != nil {
            let dns_error_rcode_server_failure: syscall::Errno = 9002
            if strings::has_suffix(err.error(), dns_error_rcode_server_failure.error()) {
                testenv::skip_flaky(t, 38111)
            }
            t.errorf("failed %s: %s", addr, err)
        }
        if names.length() == 0 {
            t.errorf("no results")
        }
        let (expected, _re_6_1) = lookup_ptr(addr)
        err = _re_6_1
        if err != nil {
            t.logf("skipping failed lookup %s test: %s", addr, err)
            continue
        }
        slices::sort(expected)
        slices::sort(names)
        if not slices::equal(expected, names) {
            t.errorf("different results %s:\texp:%v\tgot:%v", addr, to_json(expected), to_json(names))
        }
    }
}

function nslookup(qtype: string, name: string) -> (string, Error) {
    let mutable out = strings::Builder {}
    let mutable err = strings::Builder {}
    let mutable cmd = exec::command("nslookup", "-querytype=" + qtype, name)
    cmd.stdout = &out
    cmd.stderr = &err
    {
        let err = cmd.run()
        if err != nil {
            return ("", err)
        }
    }
    let r = strings::replace_all(out.string(), "\r\n", "\n")
    if strings::contains(err.string(), "can't find") {
        return (r, errors::new(err.string()))
    }
    return (r, nil)
}

function nslookup_mx(name: string) -> ([&MX], Error) {
    let mutable mx: [&MX] = nil
    let mutable err: Error = nil
    let mutable r: string = ""
    {
        (r, err) = nslookup("mx", name)
        if err != nil {
            return (mx, err)
        }
    }
    mx = ([&MX])::with_capacity(10)
    let mutable rx = regexp::must_compile("(?m)^([a-z0-9.\\-]+)\\s+mail exchanger\\s*=\\s*([0-9]+)\\s*([a-z0-9.\\-]+)$")
    for ans in rx.find_all_string_submatch(r, -1) {
        let (pref, _, _) = dtoi(ans[2])
        mx = mx.appending(&MX { host: abs_domain_name(ans[3]), pref: pref as uint16 })
    }
    rx = regexp::must_compile("(?m)^([a-z0-9.\\-]+)\\s+MX preference\\s*=\\s*([0-9]+)\\s*,\\s*mail exchanger\\s*=\\s*([a-z0-9.\\-]+)$")
    for ans in rx.find_all_string_submatch(r, -1) {
        let (pref, _, _) = dtoi(ans[2])
        mx = mx.appending(&MX { host: abs_domain_name(ans[3]), pref: pref as uint16 })
    }
    return (mx, err)
}

function nslookup_ns(name: string) -> ([&NS], Error) {
    let mutable ns: [&NS] = nil
    let mutable err: Error = nil
    let mutable r: string = ""
    {
        (r, err) = nslookup("ns", name)
        if err != nil {
            return (ns, err)
        }
    }
    ns = ([&NS])::with_capacity(10)
    let mutable rx = regexp::must_compile("(?m)^([a-z0-9.\\-]+)\\s+nameserver\\s*=\\s*([a-z0-9.\\-]+)$")
    for ans in rx.find_all_string_submatch(r, -1) {
        ns = ns.appending(&NS { host: abs_domain_name(ans[2]) })
    }
    return (ns, err)
}

function nslookup_cname(name: string) -> (string, Error) {
    let cname: string = ""
    let mutable err: Error = nil
    let mutable r: string = ""
    {
        (r, err) = nslookup("cname", name)
        if err != nil {
            return (cname, err)
        }
    }
    let mutable rx = regexp::must_compile("(?m)^([a-z0-9.\\-]+)\\s+canonical name\\s*=\\s*([a-z0-9.\\-]+)$")
    let mutable last = name
    for ans in rx.find_all_string_submatch(r, -1) {
        last = ans[2]
    }
    return (abs_domain_name(last), nil)
}

function nslookup_txt(name: string) -> ([string], Error) {
    let mutable txt: [string] = nil
    let mutable err: Error = nil
    let mutable r: string = ""
    {
        (r, err) = nslookup("txt", name)
        if err != nil {
            return (txt, err)
        }
    }
    txt = ([string])::with_capacity(10)
    let mutable rx = regexp::must_compile("(?m)^([a-z0-9.\\-]+)\\s+text\\s*=\\s*\"(.*)\"$")
    for ans in rx.find_all_string_submatch(r, -1) {
        txt = txt.appending(ans[2])
    }
    return (txt, err)
}

function ping(name: string) -> (string, Error) {
    let mutable cmd = exec::command("ping", "-n", "1", "-a", name)
    let (stdout_stderr, err) = cmd.combined_output()
    if err != nil {
        return ("", fmt::errorf("%v: %v", err, stdout_stderr as string))
    }
    let r = strings::replace_all(stdout_stderr as string, "\r\n", "\n")
    return (r, nil)
}

function lookup_ptr(name: string) -> ([string], Error) {
    let mutable ptr: [string] = nil
    let mutable err: Error = nil
    let mutable r: string = ""
    {
        (r, err) = ping(name)
        if err != nil {
            return (ptr, err)
        }
    }
    ptr = ([string])::with_capacity(10)
    let mutable rx = regexp::must_compile("(?m)(?:^Pinging|Ping)\\s+([a-zA-Z0-9.\\-]+)\\s+\\[.*$")
    for ans in rx.find_all_string_submatch(r, -1) {
        ptr = ptr.appending(abs_domain_name(ans[1]))
    }
    return (ptr, err)
}

function local_ip() -> (IP, Error) {
    let mutable err: Error = nil
    let (conn, _re_7_1) = dial("udp", "golang.org:80")
    err = _re_7_1
    if err != nil {
        return (nil, err)
    }
    defer conn.close()
    let local_addr = assert_as<&UDPAddr>(conn.local_addr())
    return (local_addr.ip, nil)
}
