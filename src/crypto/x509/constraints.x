// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/constraints.go
module x509

import bytes
import fmt
import net
import net.netip
import net.url
import slices
import strings

struct NameConstraintsSet<T: &net::IPNet | string, V: net::IP | string> {
    set: [T],
}

// NameConstraintsSet.sort_and_prune sorts the constraints using the provided comparison function, and then
// prunes any constraints that are subsets of preceding constraints using the
// provided subset function.
function (mutable nc: &NameConstraintsSet<T, V>).sort_and_prune(cmp: (T, T) -> integer, subset: (T, T) -> boolean) {
    if nc.set.length() < 2 {
        return
    }
    slices::sort_func(nc.set, cmp)
    if nc.set.length() < 2 {
        return
    }
    let mutable write_index = 1
    {
        let mutable read_index = 1
        while read_index < nc.set.length() {
            if not subset(nc.set[write_index - 1], nc.set[read_index]) {
                nc.set[write_index] = nc.set[read_index]
                write_index += 1
            }
            read_index += 1
        }
    }
    nc.set = nc.set[..<write_index]
}

// NameConstraintsSet.search does a binary search over the constraints set for the provided value
// s, using the provided comparison function cmp to find the lower bound, and
// the match function to determine if the found constraint is a prefix of s. If
// a matching constraint is found, it is returned along with true. If no
// matching constraint is found, the zero value of T and false are returned.
function (nc: &NameConstraintsSet<T, V>).search(s: V, cmp: (T, V) -> integer, match: (T, V) -> boolean) -> (T, boolean) {
    let lower_bound: T = T::zero()
    if nc.set.length() == 0 {
        return (lower_bound, false)
    }
    let (i, found) = slices::binary_search_func(nc.set, s, cmp)
    if found {
        return (nc.set[i], true)
    }
    if i < 0 {
        return (lower_bound, false)
    }
    let mutable constraint: T = T::zero()
    if i == 0 {
        constraint = nc.set[0]
    } else {
        constraint = nc.set[i - 1]
    }
    if match(constraint, s) {
        return (constraint, true)
    }
    return (lower_bound, false)
}

function ip_network_subset(mutable a: &net::IPNet, b: &net::IPNet) -> boolean {
    if not a.contains(b.ip) {
        return false
    }
    let mutable broadcast = net::IP::with_length(b.ip.length())
    for i in 0..<b.ip.length() {
        broadcast[i] = b.ip[i] | ~b.mask[i]
    }
    return a.contains(broadcast)
}

function ip_network_compare(a: &net::IPNet, b: &net::IPNet) -> integer {
    let i = bytes::compare(a.ip, b.ip)
    if i != 0 {
        return i
    }
    return bytes::compare(a.mask, b.mask)
}

function ip_binary_search(constraint: &net::IPNet, target: net::IP) -> integer {
    return bytes::compare(constraint.ip, target)
}

function ip_match(mutable constraint: &net::IPNet, target: net::IP) -> boolean {
    return constraint.contains(target)
}

struct IpConstraints {
    ipv4: &NameConstraintsSet<&net::IPNet, net::IP>,
    ipv6: &NameConstraintsSet<&net::IPNet, net::IP>,
}

function new_ip_net_constraints(l: [&net::IPNet]) -> interface { private function query(_: net::IP) -> (&net::IPNet, boolean) } {
    if l.length() == 0 {
        return nil
    }
    let mutable ipv4: [&net::IPNet] = nil
    let mutable ipv6: [&net::IPNet] = nil
    for n in l {
        {
            let masked = n.ip.mask(n.mask)
            if masked != nil and not masked.equal(n.ip) {
                n = &net::IPNet { ip: masked, mask: n.mask }
            }
        }
        if n.ip.length() == net::I_PV4LEN {
            ipv4 = ipv4.appending(n)
        } else {
            ipv6 = ipv6.appending(n)
        }
    }
    let mutable v4c: &NameConstraintsSet<&net::IPNet, net::IP> = nil
    let mutable v6c: &NameConstraintsSet<&net::IPNet, net::IP> = nil
    if ipv4.length() > 0 {
        v4c = &NameConstraintsSet<&net::IPNet, net::IP> { set: ipv4 }
        v4c.sort_and_prune(ip_network_compare, ip_network_subset)
    }
    if ipv6.length() > 0 {
        v6c = &NameConstraintsSet<&net::IPNet, net::IP> { set: ipv6 }
        v6c.sort_and_prune(ip_network_compare, ip_network_subset)
    }
    return &IpConstraints { ipv4: v4c, ipv6: v6c }
}

function (ipc: &IpConstraints).query(ip: net::IP) -> (&net::IPNet, boolean) {
    let mutable c: &NameConstraintsSet<&net::IPNet, net::IP> = nil
    if ip.length() == net::I_PV4LEN {
        c = ipc.ipv4
    } else {
        c = ipc.ipv6
    }
    if c == nil {
        return (nil, false)
    }
    return c.search(ip, ip_binary_search, ip_match)
}

// dns_has_suffix case-insensitively checks if DNS name b is a label suffix of DNS
// name a, meaning that example.com is not considered a suffix of
// testexample.com, but is a suffix of test.example.com.
// dnsHasSuffix supports the URI "leading period" constraint semantics, which
// while not explicitly defined for dNSNames in RFC 5280, are widely supported
// (see errata 5997). In particular, a constraint of ".example.com" is
// considered to only match subdomains of example.com, but not example.com
// itself.
// a and b must both be non-empty strings representing (mostly) valid DNS names.
function dns_has_suffix(a: string, b: string) -> boolean {
    let len_a = a.length()
    let len_b = b.length()
    if len_a > len_b {
        return false
    }
    let mutable i = len_a - 1
    let offset = len_a - len_b
    while i >= 0 {
        let mutable ar = a[i]
        let mutable br = b[i - offset]
        if ar == br {
            i -= 1
            continue
        }
        if br < ar {
            (ar, br) = (br, ar)
        }
        if 'A' <= ar and ar <= 'Z' and br == ar + 'a' - 'A' {
            i -= 1
            continue
        }
        return false
        i -= 1
    }
    if a[0] != '.' and len_b > len_a and b[len_b - len_a - 1] != '.' {
        return false
    }
    return true
}

// dns_compare_table contains the ASCII alphabet mapped from a characters index in
// the table to its lowercased form.
let mutable dns_compare_table: [byte; 256]

function init() {
    {
        let mutable i = 0
        while i < 256 {
            let mutable c = i as byte
            if 'A' <= c and c <= 'Z' {
                c += 'a' - 'A'
            }
            dns_compare_table[i] = c
            i += 1
        }
    }
    dns_compare_table['.'] = 0
}

// dns_compare is a case-insensitive reversed implementation of strings.Compare
// that operates from the end to the start of the strings. This is more
// efficient that allocating reversed version of a and b and using
// strings.Compare directly (even though it is highly optimized).
// NOTE: this function treats the period character ('.') as sorting above every
// other character, which is necessary for us to properly sort names into their
// correct order. This is further discussed in the init function above.
function dns_compare(a: string, b: string) -> integer {
    let mutable idx_a = a.length() - 1
    let mutable idx_b = b.length() - 1
    while idx_a >= 0 and idx_b >= 0 {
        let byte_a = dns_compare_table[a[idx_a]]
        let byte_b = dns_compare_table[b[idx_b]]
        if byte_a == byte_b {
            idx_a -= 1
            idx_b -= 1
            continue
        }
        let mutable ret = 1
        if byte_a < byte_b {
            ret = -1
        }
        return ret
    }
    let mutable ret = 0
    if idx_a < idx_b {
        ret = -1
    } else if idx_b < idx_a {
        ret = 1
    }
    return ret
}

struct DnsConstraints {
    all: boolean,
    permitted: boolean,
    constraints: &NameConstraintsSet<string, string>,
    parent_constraints: {string: string},
}

function new_dns_constraints(l: [string], permitted: boolean) -> interface { private function query(_: string) -> (string, boolean) } {
    if l.length() == 0 {
        return nil
    }
    for n in l {
        if n.length() == 0 {
            return &DnsConstraints { all: true }
        }
    }
    let constraints = slices::clone(l)
    let mutable nc = &DnsConstraints { constraints: &NameConstraintsSet<string, string> { set: constraints }, permitted: permitted }
    nc.constraints.sort_and_prune(dns_compare, dns_has_suffix)
    if not permitted {
        let mutable parent_constraints = ({string: string})::new()
        for name in nc.constraints.set {
            name = strings::to_lower(name)
            let trimmed_name = trim_first_label(name)
            if trimmed_name == "" {
                continue
            }
            parent_constraints[trimmed_name] = name
        }
        if parent_constraints.length() > 0 {
            nc.parent_constraints = parent_constraints
        }
    }
    return nc
}

function (mutable dnc: &DnsConstraints).query(mutable s: string) -> (string, boolean) {
    if dnc.all {
        return ("", true)
    }
    let (constraint, match) = dnc.constraints.search(s, dns_compare, dns_has_suffix)
    if match {
        return (constraint, true)
    }
    if not dnc.permitted and s.length() > 0 and s[0] == '*' {
        s = strings::to_lower(s)
        let trimmed = trim_first_label(s)
        {
            let (constraint, found) = dnc.parent_constraints[trimmed]
            if found {
                return (constraint, true)
            }
        }
    }
    return ("", false)
}

struct EmailConstraints {
    dns_constraints: interface { private function query(_: string) -> (string, boolean) },
    full_emails: {Rfc2821Mailbox: struct {}},
}

function new_email_constraints(l: [string], permitted: boolean) -> interface { private function query(_: Rfc2821Mailbox) -> (string, boolean) } {
    if l.length() == 0 {
        return nil
    }
    let mutable exact_map = ({Rfc2821Mailbox: struct {}})::new()
    let mutable domains: [string] = nil
    for c in l {
        if not strings::contains_rune(c, '@') {
            domains = domains.appending(c)
            continue
        }
        let (mutable parsed, ok) = parse_rfc2821_mailbox(c)
        if not ok {
            continue
        }
        parsed.domain = strings::to_lower(parsed.domain)
        exact_map[parsed] = struct {}
    }
    let mutable ec = &EmailConstraints { full_emails: exact_map }
    if domains.length() > 0 {
        ec.dns_constraints = new_dns_constraints(domains, permitted)
    }
    return ec
}

function (ec: &EmailConstraints).query(s: Rfc2821Mailbox) -> (string, boolean) {
    if ec.full_emails.length() > 0 {
        {
            let (_, ok) = ec.full_emails[s]
            if ok {
                return (fmt::sprintf("%s@%s", s.local, s.domain), true)
            }
        }
    }
    if ec.dns_constraints == nil {
        return ("", false)
    }
    let (constraint, found) = ec.dns_constraints.query(s.domain)
    return (constraint, found)
}

struct Constraints<T, V> {
    constraint_type: string,
    permitted: interface { private function query(_: V) -> (T, boolean) },
    excluded: interface { private function query(_: V) -> (T, boolean) },
}

function check_constraints<T: string | &net::IPNet, V, P: string | net::IP | ParsedURI | Rfc2821Mailbox>(c: Constraints<T, V>, s: V, p: P) -> Error {
    if c.permitted != nil {
        {
            let (_, found) = c.permitted.query(s)
            if not found {
                return fmt::errorf("%s %q is not permitted by any constraint", c.constraint_type, p)
            }
        }
    }
    if c.excluded != nil {
        {
            let (constraint, found) = c.excluded.query(s)
            if found {
                return fmt::errorf("%s %q is excluded by constraint %q", c.constraint_type, p, constraint)
            }
        }
    }
    return nil
}

struct ChainConstraints {
    ip: Constraints<&net::IPNet, net::IP>,
    dns: Constraints<string, string>,
    uri: Constraints<string, string>,
    email: Constraints<string, Rfc2821Mailbox>,
    index: integer,
    next: &ChainConstraints,
}

function (cc: &ChainConstraints).check(dns: [string], uris: [ParsedURI], emails: [Rfc2821Mailbox], ips: [net::IP]) -> Error {
    for ip in ips {
        {
            let err = check_constraints(cc.ip, ip, ip)
            if err != nil {
                return err
            }
        }
    }
    for d in dns {
        if not domain_name_valid(d, false) {
            return fmt::errorf("x509: cannot parse dnsName %q", d)
        }
        {
            let err = check_constraints(cc.dns, d, d)
            if err != nil {
                return err
            }
        }
    }
    for u in uris {
        if not domain_name_valid(u.domain, false) {
            return fmt::errorf("x509: internal error: URI SAN %q failed to parse", u)
        }
        {
            let err = check_constraints(cc.uri, u.domain, u)
            if err != nil {
                return err
            }
        }
    }
    for e in emails {
        if not domain_name_valid(e.domain, false) {
            return fmt::errorf("x509: cannot parse rfc822Name %q", e)
        }
        {
            let err = check_constraints(cc.email, e, e)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function check_chain_constraints(chain: [&Certificate]) -> Error {
    let mutable current_constraints: &ChainConstraints = nil
    let mutable last: &ChainConstraints = nil
    for (i, c) in chain {
        if not c.has_name_constraints() {
            continue
        }
        let cc = &ChainConstraints {
            ip: Constraints<&net::IPNet, net::IP> { constraint_type: "IP address", permitted: new_ip_net_constraints(c.permitted_ip_ranges), excluded: new_ip_net_constraints(c.excluded_ip_ranges) },
            dns: Constraints<string, string> { constraint_type: "DNS name", permitted: new_dns_constraints(c.permitted_dns_domains, true), excluded: new_dns_constraints(c.excluded_dns_domains, false) },
            uri: Constraints<string, string> { constraint_type: "URI", permitted: new_dns_constraints(c.permitted_uri_domains, true), excluded: new_dns_constraints(c.excluded_uri_domains, false) },
            email: Constraints<string, Rfc2821Mailbox> { constraint_type: "email address", permitted: new_email_constraints(c.permitted_email_addresses, true), excluded: new_email_constraints(c.excluded_email_addresses, false) },
            index: i,
        }
        if current_constraints == nil {
            current_constraints = cc
            last = cc
        } else if last != nil {
            last.next = cc
            last = cc
        }
    }
    if current_constraints == nil {
        return nil
    }
    for (i, c) in chain {
        if not c.has_san_extension() {
            continue
        }
        if i >= current_constraints.index {
            while current_constraints.index <= i {
                if current_constraints.next == nil {
                    return nil
                }
                current_constraints = current_constraints.next
            }
        }
        let (uris, mutable err) = parse_ur_is(c.ur_is)
        if err != nil {
            return err
        }
        let mutable emails: [Rfc2821Mailbox] = nil
        (emails, err) = parse_mailboxes(c.email_addresses)
        if err != nil {
            return err
        }
        {
            let mutable n = current_constraints
            while n != nil {
                {
                    let err = n.check(c.dns_names, uris, emails, c.ip_addresses)
                    if err != nil {
                        return err
                    }
                }
                n = n.next
            }
        }
    }
    return nil
}

struct ParsedURI {
    uri: &url::URL,
    domain: string,
}

export function (mutable u: ParsedURI).string() -> string {
    return u.uri.string()
}

function parse_ur_is(uris: [&url::URL]) -> ([ParsedURI], Error) {
    let mutable parsed = ([ParsedURI])::with_capacity(uris.length())
    for uri in uris {
        let mutable host = strings::to_lower(uri.host)
        if host.length() == 0 {
            return (nil, fmt::errorf("URI with empty host (%q) cannot be matched against constraints", uri.string()))
        }
        if strings::contains(host, ":") and not strings::has_suffix(host, "]") {
            let mutable err: Error = nil
            (host, _, err) = net::split_host_port(uri.host)
            if err != nil {
                return (nil, fmt::errorf("cannot parse URI host %q: %v", uri.host, err))
            }
        }
        {
            let (_, err) = netip::parse_addr(host)
            if err == nil or (strings::has_prefix(host, "[") and strings::has_suffix(host, "]")) {
                return (nil, fmt::errorf("URI with IP (%q) cannot be matched against constraints", uri.string()))
            }
        }
        parsed = parsed.appending(ParsedURI { uri: uri, domain: host })
    }
    return (parsed, nil)
}

function parse_mailboxes(emails: [string]) -> ([Rfc2821Mailbox], Error) {
    let mutable parsed = ([Rfc2821Mailbox])::with_capacity(emails.length())
    for email in emails {
        let (mutable mailbox, ok) = parse_rfc2821_mailbox(email)
        if not ok {
            return (nil, fmt::errorf("cannot parse rfc822Name %q", email))
        }
        mailbox.domain = strings::to_lower(mailbox.domain)
        parsed = parsed.appending(mailbox)
    }
    return (parsed, nil)
}

function trim_first_label(dns_name: string) -> string {
    let first_dot_ind = strings::index_byte(dns_name, '.')
    if first_dot_ind < 0 {
        return ""
    }
    return dns_name[first_dot_ind..]
}
