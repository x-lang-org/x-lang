// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dnsclient.go
module net

import cmp
import internal.bytealg
import internal.strconv
import slices
import unsafe as _
import "golang.org/x/net/dns/dnsmessage"

// provided by runtime
//go:linkname runtime_rand runtime.rand
extern function runtime_rand() -> uint64

//go:linkname rand_int net.randInt
function rand_int() -> integer {
    return ((runtime_rand() as uint) >> 1) as integer
}

//go:linkname rand_intn net.randIntn
function rand_intn(n: integer) -> integer {
    return rand_int() % n
}

// reverseaddr returns the in-addr.arpa. or ip6.arpa. hostname of the IP
// address addr suitable for rDNS (PTR) record lookup or an error if it fails
// to parse the IP address.
function reverseaddr(addr: string) -> (string, Error) {
    let ip = parse_ip(addr)
    if ip == nil {
        return ("", &DNSError { err: "unrecognized address", name: addr })
    }
    if ip.to4() != nil {
        return (strconv::itoa(ip[15] as integer) + "." + strconv::itoa(ip[14] as integer) + "." + strconv::itoa(ip[13] as integer) + "." + strconv::itoa(ip[12] as integer) + ".in-addr.arpa.", nil)
    }
    let mutable buf = ([byte])::with_capacity(ip.length() * 4 + "ip6.arpa.".length())
    {
        let mutable i = ip.length() - 1
        while i >= 0 {
            let v = ip[i]
            buf = buf.appending_all([HEX_DIGIT[v & 0xF], '.', HEX_DIGIT[v >> 4], '.'])
            i -= 1
        }
    }
    buf = buf.extend("ip6.arpa.")
    return (buf as string, nil)
}

//go:linkname equal_ascii_name net.equalASCIIName
function equal_ascii_name(x: dnsmessage::Name, y: dnsmessage::Name) -> boolean {
    if x.length != y.length {
        return false
    }
    {
        let mutable i = 0
        while i < x.length as integer {
            let mutable a = x.data[i]
            let mutable b = y.data[i]
            if 'A' <= a and a <= 'Z' {
                a += 0x20
            }
            if 'A' <= b and b <= 'Z' {
                b += 0x20
            }
            if a != b {
                return false
            }
            i += 1
        }
    }
    return true
}

// is_domain_name checks if a string is a presentation-format domain name
// (currently restricted to hostname-compatible "preferred name" LDH labels and
// SRV-like "underscore labels"; see golang.org/issue/12421).
// isDomainName should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/sagernet/sing
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname is_domain_name net.isDomainName
function is_domain_name(s: string) -> boolean {
    if s == "." {
        return true
    }
    let l = s.length()
    if l == 0 or l > 254 or (l == 254 and s[l - 1] != '.') {
        return false
    }
    let mutable last = '.' as byte
    let mutable non_numeric = false
    let mutable partlen = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            when {
                ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or c == '_' => {
                    non_numeric = true
                    partlen += 1
                }
                '0' <= c and c <= '9' => {
                    partlen += 1
                }
                c == '-' => {
                    if last == '.' {
                        return false
                    }
                    partlen += 1
                    non_numeric = true
                }
                c == '.' => {
                    if last == '.' or last == '-' {
                        return false
                    }
                    if partlen > 63 or partlen == 0 {
                        return false
                    }
                    partlen = 0
                }
                _ => {
                    return false
                }
            }
            last = c
            i += 1
        }
    }
    if last == '-' or partlen > 63 {
        return false
    }
    return non_numeric
}

//go:linkname abs_domain_name net.absDomainName
// abs_domain_name returns an absolute domain name which ends with a
// trailing dot to match pure Go reverse resolver and all other lookup
// routines.
// See golang.org/issue/12189.
// But we don't want to add dots for local names from /etc/hosts.
// It's hard to tell so we settle on the heuristic that names without dots
// (like "localhost" or "myhost") do not get trailing dots, but any other
// names do.
function abs_domain_name(mutable s: string) -> string {
    if bytealg::index_byte_string(s, '.') != -1 and s[s.length() - 1] != '.' {
        s += "."
    }
    return s
}

// An SRV represents a single DNS SRV record.
export struct SRV {
    export target: string,
    export port: uint16,
    export priority: uint16,
    export weight: uint16,
}

// ByPriorityWeight sorts SRV records by ascending priority and weight.
type ByPriorityWeight = [&SRV]

// ByPriorityWeight.shuffle_by_weight shuffles SRV records by weight using the algorithm
// described in RFC 2782.
function (mutable addrs: ByPriorityWeight).shuffle_by_weight() {
    let mutable sum = 0
    for addr in addrs {
        sum += addr.weight as integer
    }
    while sum > 0 and addrs.length() > 1 {
        let mutable s = 0
        let n = rand_intn(sum)
        for i in 0..<addrs.length() {
            s += addrs[i].weight as integer
            if s > n {
                if i > 0 {
                    (addrs[0], addrs[i]) = (addrs[i], addrs[0])
                }
                break
            }
        }
        sum -= addrs[0].weight as integer
        addrs = addrs[1..]
    }
}

// ByPriorityWeight.sort reorders SRV records as specified in RFC 2782.
function (addrs: ByPriorityWeight).sort() {
    slices::sort_func(addrs, function(a: &SRV, b: &SRV) -> integer {
        {
            let r = cmp::compare(a.priority, b.priority)
            if r != 0 {
                return r
            }
        }
        return cmp::compare(a.weight, b.weight)
    })
    let mutable i = 0
    {
        let mutable j = 1
        while j < addrs.length() {
            if addrs[i].priority != addrs[j].priority {
                addrs[i..<j].shuffle_by_weight()
                i = j
            }
            j += 1
        }
    }
    addrs[i..].shuffle_by_weight()
}

// An MX represents a single DNS MX record.
export struct MX {
    export host: string,
    export pref: uint16,
}

// ByPref sorts MX records by preference
type ByPref = [&MX]

// ByPref.sort reorders MX records as specified in RFC 5321.
function (mutable s: ByPref).sort() {
    for i in 0..<s.length() {
        let j = rand_intn(i + 1)
        (s[i], s[j]) = (s[j], s[i])
    }
    slices::sort_func(s, function(a: &MX, b: &MX) -> integer {
        return cmp::compare(a.pref, b.pref)
    })
}

// An NS represents a single DNS NS record.
export struct NS {
    export host: string,
}
