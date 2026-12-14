// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dnsname_test.go
module net

import strings
import testing

struct DnsNameTest {
    name: string,
    result: boolean,
}

let dns_name_tests: [DnsNameTest] = [
    DnsNameTest { name: "_xmpp-server._tcp.google.com", result: true },
    DnsNameTest { name: "foo.com", result: true },
    DnsNameTest { name: "1foo.com", result: true },
    DnsNameTest { name: "26.0.0.73.com", result: true },
    DnsNameTest { name: "10-0-0-1", result: true },
    DnsNameTest { name: "fo-o.com", result: true },
    DnsNameTest { name: "fo1o.com", result: true },
    DnsNameTest { name: "foo1.com", result: true },
    DnsNameTest { name: "a.b..com", result: false },
    DnsNameTest { name: "a.b-.com", result: false },
    DnsNameTest { name: "a.b.com-", result: false },
    DnsNameTest { name: "a.b..", result: false }, DnsNameTest { name: "b.com.", result: true }
]

function emit_dns_name_test(ch: Channel<DnsNameTest>) {
    defer ch.close()
    let mutable char63 = ""
    {
        let mutable i = 0
        while i < 63 {
            char63 += "a"
            i += 1
        }
    }
    let char64 = char63 + "a"
    let long_domain = strings::repeat(char63 + ".", 5) + "example"
    for tc in dns_name_tests {
        ch.send(tc)
    }
    ch.send(DnsNameTest { name: char63 + ".com", result: true })
    ch.send(DnsNameTest { name: char64 + ".com", result: false })
    ch.send(DnsNameTest { name: long_domain[long_domain.length() - 253..], result: true })
    ch.send(DnsNameTest { name: long_domain[long_domain.length() - 253..] + ".", result: true })
    ch.send(DnsNameTest { name: long_domain[long_domain.length() - 254..], result: false })
}

export function test_dns_name(mutable t: &testing::T) {
    let ch = Channel<DnsNameTest>::new()
    concurrently { emit_dns_name_test(ch) }
    for tc in ch {
        if is_domain_name(tc.name) != tc.result {
            t.common.errorf("isDomainName(%q) = %v; want %v", tc.name, not tc.result, tc.result)
        }
    }
}

export function benchmark_dns_name(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    let benchmarks = dns_name_tests.extend([DnsNameTest { name: strings::repeat("a", 63), result: true }, DnsNameTest { name: strings::repeat("a", 64), result: false }])
    {
        let mutable n = 0
        while n < b.n {
            for tc in benchmarks {
                if is_domain_name(tc.name) != tc.result {
                    b.common.errorf("isDomainName(%q) = %v; want %v", tc.name, not tc.result, tc.result)
                }
            }
            n += 1
        }
    }
}
