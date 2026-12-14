// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/lookup.go
module net

import context
import errors
import internal.nettrace
import internal.singleflight
import internal.stringslite
import net.netip
import sync
import "golang.org/x/net/dns/dnsmessage"
import time

// protocols contains minimal mappings between internet protocol
// names and numbers for platforms that don't have a complete list of
// protocol numbers.
// See https://www.iana.org/assignments/protocol-numbers
// On Unix, this map is augmented by readProtocols via lookupProtocol.
let mutable protocols = { "icmp": 1, "igmp": 2, "tcp": 6, "udp": 17, "ipv6-icmp": 58 }

// services contains minimal mappings between services names and port
// numbers for platforms that don't have a complete list of port numbers.
// See https://www.iana.org/assignments/service-names-port-numbers
// On Unix, this map is augmented by readServices via goLookupPort.
let mutable services = { "udp": { "domain": 53 }, "tcp": {
    "ftp": 21,
    "ftps": 990,
    "gopher": 70,
    "http": 80,
    "https": 443,
    "imap2": 143,
    "imap3": 220,
    "imaps": 993,
    "pop3": 110,
    "pop3s": 995,
    "smtp": 25,
    "submissions": 465,
    "ssh": 22,
    "telnet": 23,
} }

// dns_wait_group can be used by tests to wait for all DNS tasks to
// complete. This avoids races on the test hooks.
let mutable dns_wait_group: sync::WaitGroup

const MAX_PROTO_LENGTH = "RSVP-E2E-IGNORE".length() + 10

function lookup_protocol_map(name: string) -> (integer, Error) {
    let lower_protocol: [byte; MAX_PROTO_LENGTH] = ([byte; 25])::zero()
    let n = lower_protocol[..].copy_from(name)
    lower_ascii_bytes(lower_protocol[..<n])
    let (proto, found) = protocols[lower_protocol[..<n] as string]
    if not found or n != name.length() {
        return (0, &AddrError { err: "unknown IP protocol specified", addr: name })
    }
    return (proto, nil)
}

// MAX_PORT_BUF_SIZE is the longest reasonable name of a service
// (non-numeric port).
// Currently the longest known IANA-unregistered name is
// "mobility-header", so we use that length, plus some slop in case
// something longer is added in the future.
const MAX_PORT_BUF_SIZE = "mobility-header".length() + 10

function lookup_port_map(network: string, service: string) -> (integer, Error) {
    when network is {
        "ip" => {
            {
                let (p, err) = lookup_port_map_with_network("tcp", "ip", service)
                if err == nil {
                    return (p, nil)
                }
            }
            return lookup_port_map_with_network("udp", "ip", service)
        }
        "tcp" | "tcp4" | "tcp6" => {
            return lookup_port_map_with_network("tcp", "tcp", service)
        }
        "udp" | "udp4" | "udp6" => {
            return lookup_port_map_with_network("udp", "udp", service)
        }
    }
    return (0, &DNSError { err: "unknown network", name: network + "/" + service })
}

function lookup_port_map_with_network(network: string, err_network: string, service: string) -> (integer, Error) {
    {
        let (m, ok) = services[network]
        if ok {
            let lower_service: [byte; MAX_PORT_BUF_SIZE] = ([byte; 25])::zero()
            let n = lower_service[..].copy_from(service)
            lower_ascii_bytes(lower_service[..<n])
            {
                let (port, ok) = m[lower_service[..<n] as string]
                if ok and n == service.length() {
                    return (port, nil)
                }
            }
            return (0, new_dns_error(err_unknown_port, err_network + "/" + service, ""))
        }
    }
    return (0, &DNSError { err: "unknown network", name: err_network + "/" + service })
}

// ip_version returns the provided network's IP version: '4', '6' or 0
// if network does not end in a '4' or '6' byte.
function ip_version(network: string) -> byte {
    if network == "" {
        return 0
    }
    let mutable n = network[network.length() - 1]
    if n != '4' and n != '6' {
        n = 0
    }
    return n
}

// default_resolver is the resolver used by the package-level Lookup
// functions and by Dialers without a specified Resolver.
export let mutable default_resolver = &Resolver {}

// A Resolver looks up names and numbers.
// A nil *Resolver is equivalent to a zero Resolver.
export struct Resolver {
    export prefer_go: boolean,
    export strict_errors: boolean,
    export dial: (context::Context, string, string) -> (Conn, Error),
    lookup_group: singleflight::Group,
}

function (r: &Resolver).prefer_go_inner() -> boolean {
    return r != nil and r.prefer_go
}

function (r: &Resolver).strict_errors_inner() -> boolean {
    return r != nil and r.strict_errors
}

function (mutable r: &Resolver).get_lookup_group() -> &singleflight::Group {
    if r == nil {
        return &default_resolver.lookup_group
    }
    return &r.lookup_group
}

// lookup_host looks up the given host using the local resolver.
// It returns a slice of that host's addresses.
// LookupHost uses `context::background` internally; to specify the context, use
// `Resolver.lookup_host`.
export function lookup_host(host: string) -> ([string], Error) {
    return default_resolver.lookup_host(context::background(), host)
}

// Resolver.lookup_host looks up the given host using the local resolver.
// It returns a slice of that host's addresses.
export function (mutable r: &Resolver).lookup_host(ctx: context::Context, host: string) -> ([string], Error) {
    if host == "" {
        return (nil, new_dns_error(err_no_such_host, host, ""))
    }
    {
        let (_, err) = netip::parse_addr(host)
        if err == nil {
            return ([host], nil)
        }
    }
    return r.lookup_host_inner(ctx, host)
}

// lookup_ip looks up host using the local resolver.
// It returns a slice of that host's IPv4 and IPv6 addresses.
export function lookup_ip(host: string) -> ([IP], Error) {
    let (addrs, err) = default_resolver.lookup_ip_addr(context::background(), host)
    if err != nil {
        return (nil, err)
    }
    let mutable ips = ([IP])::with_length(addrs.length())
    for (i, ia) in addrs {
        ips[i] = ia.ip
    }
    return (ips, nil)
}

// Resolver.lookup_ip_addr looks up host using the local resolver.
// It returns a slice of that host's IPv4 and IPv6 addresses.
export function (mutable r: &Resolver).lookup_ip_addr(ctx: context::Context, host: string) -> ([IPAddr], Error) {
    return r.lookup_ip_addr_inner(ctx, "ip", host)
}

// Resolver.lookup_ip looks up host for the given network using the local resolver.
// It returns a slice of that host's IP addresses of the type specified by
// network.
// network must be one of "ip", "ip4" or "ip6".
export function (mutable r: &Resolver).lookup_ip(ctx: context::Context, network: string, host: string) -> ([IP], Error) {
    let (addrs, err) = r.lookup_ip_addr_list(ctx, network, host)
    if err != nil {
        return (nil, err)
    }
    let mutable ips = ([IP])::with_capacity(addrs.length())
    for addr in addrs {
        ips = ips.appending((assert_as<&IPAddr>(addr)).ip)
    }
    return (ips, nil)
}

function (mutable r: &Resolver).lookup_ip_addr_list(ctx: context::Context, network: string, host: string) -> (AddrList, Error) {
    let (afnet, _, err) = parse_network(ctx, network, false)
    if err != nil {
        return (nil, err)
    }
    when afnet is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, network as UnknownNetworkError)
        }
    }
    if host == "" {
        return (nil, new_dns_error(err_no_such_host, host, ""))
    }
    return r.internet_addr_list(ctx, afnet, host)
}

// Resolver.lookup_net_ip looks up host using the local resolver.
// It returns a slice of that host's IP addresses of the type specified by
// network.
// The network must be one of "ip", "ip4" or "ip6".
export function (mutable r: &Resolver).lookup_net_ip(ctx: context::Context, network: string, host: string) -> ([netip::Addr], Error) {
    let (addrs, err) = r.lookup_ip_addr_list(ctx, network, host)
    if err != nil {
        return (nil, err)
    }
    let mutable ret = ([netip::Addr])::with_capacity(addrs.length())
    for addr in addrs {
        let addr = assert_as<&IPAddr>(addr)
        {
            let (a, ok) = netip::addr_from_slice(addr.ip)
            if ok {
                ret = ret.appending(a.with_zone(addr.zone))
            }
        }
    }
    return (ret, nil)
}

// OnlyValuesCtx is a context that uses an underlying context
// for value lookup if the underlying context hasn't yet expired.
struct OnlyValuesCtx {
    export context: context::Context,
    lookup_values: context::Context,
}

export function (self_recv: OnlyValuesCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: OnlyValuesCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: OnlyValuesCtx).err() -> Error {
    return self_recv.context.err()
}

// OnlyValuesCtx.value performs a lookup if the original context hasn't expired.
export function (ovc: &OnlyValuesCtx).value(key: any) -> any {
    wait race {
        ovc.lookup_values.done().receive() => {
            return nil
        }
        _ => {
            return ovc.lookup_values.value(key)
        }
    }
}

// with_unexpired_values_preserved returns a context.Context that only uses lookupCtx
// for its values, otherwise it is never canceled and has no deadline.
// If the lookup context expires, any looked up values will return nil.
// See Issue 28600.
function with_unexpired_values_preserved(lookup_ctx: context::Context) -> context::Context {
    return &OnlyValuesCtx { context: context::background(), lookup_values: lookup_ctx }
}

// Resolver.lookup_ip_addr_inner looks up host using the local resolver and particular network.
// It returns a slice of that host's IPv4 and IPv6 addresses.
function (mutable r: &Resolver).lookup_ip_addr_inner(ctx: context::Context, network: string, host: string) -> ([IPAddr], Error) {
    if host == "" {
        return (nil, new_dns_error(err_no_such_host, host, ""))
    }
    {
        let (ip, err) = netip::parse_addr(host)
        if err == nil {
            return ([IPAddr { ip: (ip.as_slice() as IP).to16(), zone: ip.zone() }], nil)
        }
    }
    let (trace, _) = try_as<&nettrace::Trace>(ctx.value(nettrace::TraceKey {}))
    if trace != nil and trace.dns_start != nil {
        trace.dns_start(host)
    }
    let mutable resolver_func = r.lookup_ip_inner
    {
        let (alt, _) = try_as<(context::Context, string, string) -> ([IPAddr], Error)>(ctx.value(nettrace::LookupIPAltResolverKey {}))
        if alt != nil {
            resolver_func = alt
        }
    }
    let (lookup_group_ctx, lookup_group_cancel) = context::with_cancel(with_unexpired_values_preserved(ctx))
    let lookup_key = network + "\000" + host
    dns_wait_group.add(1)
    let ch = r.get_lookup_group().do_chan(lookup_key, function() -> (any, Error) {
        return test_hook_lookup_ip(lookup_group_ctx, resolver_func, network, host)
    })
    let dns_wait_group_done = function(ch: Channel<singleflight::Result>, cancel_fn: context::CancelFunc) {
        ch.receive()
        dns_wait_group.done()
        cancel_fn()
    }
    wait race {
        ctx.done().receive() => {
            if r.get_lookup_group().forget_unshared(lookup_key) {
                lookup_group_cancel()
                concurrently { dns_wait_group_done(ch, function() {
                }) }
            } else {
                concurrently { dns_wait_group_done(ch, lookup_group_cancel) }
            }
            let err = new_dns_error(map_err(ctx.err()), host, "")
            if trace != nil and trace.dns_done != nil {
                trace.dns_done(nil, false, err)
            }
            return (nil, err)
        }
        let r = ch.receive() => {
            dns_wait_group.done()
            lookup_group_cancel()
            let mutable err = r.err
            if err != nil {
                {
                    let (_, ok) = try_as<&DNSError>(err)
                    if not ok {
                        err = new_dns_error(map_err(err), host, "")
                    }
                }
            }
            if trace != nil and trace.dns_done != nil {
                let (addrs, _) = try_as<[IPAddr]>(r.val)
                trace.dns_done(ip_addrs_eface(addrs), r.shared, err)
            }
            return lookup_ip_return(r.val, err, r.shared)
        }
    }
}

// lookup_ip_return turns the return values from singleflight.Do into
// the return values from LookupIP.
function lookup_ip_return(addrsi: any, err: Error, shared: boolean) -> ([IPAddr], Error) {
    if err != nil {
        return (nil, err)
    }
    let mutable addrs = assert_as<[IPAddr]>(addrsi)
    if shared {
        let clone = ([IPAddr])::with_length(addrs.length())
        clone.copy_from(addrs)
        addrs = clone
    }
    return (addrs, nil)
}

// ip_addrs_eface returns an empty interface slice of addrs.
function ip_addrs_eface(addrs: [IPAddr]) -> [any] {
    let mutable s = ([any])::with_length(addrs.length())
    for (i, v) in addrs {
        s[i] = v
    }
    return s
}

// lookup_port looks up the port for the given network and service.
// LookupPort uses `context::background` internally; to specify the context, use
// `Resolver.lookup_port`.
export function lookup_port(network: string, service: string) -> (integer, Error) {
    return default_resolver.lookup_port(context::background(), network, service)
}

// Resolver.lookup_port looks up the port for the given network and service.
// The network must be one of "tcp", "tcp4", "tcp6", "udp", "udp4", "udp6" or "ip".
export function (mutable r: &Resolver).lookup_port(ctx: context::Context, mutable network: string, service: string) -> (integer, Error) {
    let mutable port: integer = 0
    let mutable err: Error = nil
    let mutable needs_lookup: boolean = false
    (port, needs_lookup) = parse_port(service)
    if needs_lookup {
        when network is {
            "tcp" | "tcp4" | "tcp6" | "udp" | "udp4" | "udp6" | "ip" => {
            }
            "" => {
                network = "ip"
            }
            _ => {
                return (0, &AddrError { err: "unknown network", addr: network })
            }
        }
        (port, err) = r.lookup_port_inner(ctx, network, service)
        if err != nil {
            return (0, err)
        }
    }
    if 0 > port or port > 65535 {
        return (0, &AddrError { err: "invalid port", addr: service })
    }
    return (port, nil)
}

// lookup_cname returns the canonical name for the given host.
// Callers that do not care about the canonical name can call
// `lookup_host` or `lookup_ip` directly; both take care of resolving
// the canonical name as part of the lookup.
// A canonical name is the final name after following zero
// or more CNAME records.
// LookupCNAME does not return an error if host does not
// contain DNS "CNAME" records, as long as host resolves to
// address records.
// The returned canonical name is validated to be a properly
// formatted presentation-format domain name.
// LookupCNAME uses `context::background` internally; to specify the context, use
// `Resolver.lookup_cname`.
export function lookup_cname(host: string) -> (string, Error) {
    return default_resolver.lookup_cname(context::background(), host)
}

// Resolver.lookup_cname returns the canonical name for the given host.
// Callers that do not care about the canonical name can call
// `lookup_host` or `lookup_ip` directly; both take care of resolving
// the canonical name as part of the lookup.
// A canonical name is the final name after following zero
// or more CNAME records.
// LookupCNAME does not return an error if host does not
// contain DNS "CNAME" records, as long as host resolves to
// address records.
// The returned canonical name is validated to be a properly
// formatted presentation-format domain name.
export function (mutable r: &Resolver).lookup_cname(ctx: context::Context, host: string) -> (string, Error) {
    let (cname, err) = r.lookup_cname_inner(ctx, host)
    if err != nil {
        return ("", err)
    }
    if not is_domain_name(cname) {
        return ("", &DNSError { err: err_malformed_dns_records_detail, name: host })
    }
    return (cname, nil)
}

// lookup_srv tries to resolve an `SRV` query of the given service,
// protocol, and domain name. The proto is "tcp" or "udp".
// The returned records are sorted by priority and randomized
// by weight within a priority.
// LookupSRV constructs the DNS name to look up following RFC 2782.
// That is, it looks up _service._proto.name. To accommodate services
// publishing SRV records under non-standard names, if both service
// and proto are empty strings, LookupSRV looks up name directly.
// The returned cname is the owner name from the first SRV answer
// record, which is typically the constructed DNS name
// (_service._proto.name) but may differ if CNAME records redirect
// the query to another name.
// The returned service names are validated to be properly
// formatted presentation-format domain names. If the response contains
// invalid names, those records are filtered out and an error
// will be returned alongside the remaining results, if any.
export function lookup_srv(service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    return default_resolver.lookup_srv(context::background(), service, proto, name)
}

// Resolver.lookup_srv tries to resolve an `SRV` query of the given service,
// protocol, and domain name. The proto is "tcp" or "udp".
// The returned records are sorted by priority and randomized
// by weight within a priority.
// LookupSRV constructs the DNS name to look up following RFC 2782.
// That is, it looks up _service._proto.name. To accommodate services
// publishing SRV records under non-standard names, if both service
// and proto are empty strings, LookupSRV looks up name directly.
// The returned cname is the owner name from the first SRV answer
// record, which is typically the constructed DNS name
// (_service._proto.name) but may differ if CNAME records redirect
// the query to another name.
// The returned service names are validated to be properly
// formatted presentation-format domain names. If the response contains
// invalid names, those records are filtered out and an error
// will be returned alongside the remaining results, if any.
export function (mutable r: &Resolver).lookup_srv(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    let (cname, addrs, err) = r.lookup_srv_inner(ctx, service, proto, name)
    if err != nil {
        return ("", nil, err)
    }
    if cname != "" and not is_domain_name(cname) {
        return ("", nil, &DNSError { err: "SRV header name is invalid", name: name })
    }
    let mutable filtered_addrs = ([&SRV])::with_capacity(addrs.length())
    for addr in addrs {
        if addr == nil {
            continue
        }
        if not is_domain_name(addr.target) {
            continue
        }
        filtered_addrs = filtered_addrs.appending(addr)
    }
    if addrs.length() != filtered_addrs.length() {
        return (cname, filtered_addrs, &DNSError { err: err_malformed_dns_records_detail, name: name })
    }
    return (cname, filtered_addrs, nil)
}

// lookup_mx returns the DNS MX records for the given domain name sorted by preference.
// The returned mail server names are validated to be properly
// formatted presentation-format domain names, or numeric IP addresses.
// If the response contains invalid names, those records are filtered out
// and an error will be returned alongside the remaining results, if any.
// LookupMX uses `context::background` internally; to specify the context, use
// `Resolver.lookup_mx`.
export function lookup_mx(name: string) -> ([&MX], Error) {
    return default_resolver.lookup_mx(context::background(), name)
}

// Resolver.lookup_mx returns the DNS MX records for the given domain name sorted by preference.
// The returned mail server names are validated to be properly
// formatted presentation-format domain names, or numeric IP addresses.
// If the response contains invalid names, those records are filtered out
// and an error will be returned alongside the remaining results, if any.
export function (mutable r: &Resolver).lookup_mx(ctx: context::Context, name: string) -> ([&MX], Error) {
    let (records, err) = r.lookup_mx_inner(ctx, name)
    if err != nil {
        return (nil, err)
    }
    let mutable filtered_mx = ([&MX])::with_capacity(records.length())
    for mx in records {
        if mx == nil {
            continue
        }
        if not is_domain_name(mx.host) {
            let (ip, err) = netip::parse_addr(stringslite::trim_suffix(mx.host, "."))
            if err != nil or ip.zone() != "" {
                continue
            }
        }
        filtered_mx = filtered_mx.appending(mx)
    }
    if records.length() != filtered_mx.length() {
        return (filtered_mx, &DNSError { err: err_malformed_dns_records_detail, name: name })
    }
    return (filtered_mx, nil)
}

// lookup_ns returns the DNS NS records for the given domain name.
// The returned name server names are validated to be properly
// formatted presentation-format domain names. If the response contains
// invalid names, those records are filtered out and an error
// will be returned alongside the remaining results, if any.
// LookupNS uses `context::background` internally; to specify the context, use
// `Resolver.lookup_ns`.
export function lookup_ns(name: string) -> ([&NS], Error) {
    return default_resolver.lookup_ns(context::background(), name)
}

// Resolver.lookup_ns returns the DNS NS records for the given domain name.
// The returned name server names are validated to be properly
// formatted presentation-format domain names. If the response contains
// invalid names, those records are filtered out and an error
// will be returned alongside the remaining results, if any.
export function (mutable r: &Resolver).lookup_ns(ctx: context::Context, name: string) -> ([&NS], Error) {
    let (records, err) = r.lookup_ns_inner(ctx, name)
    if err != nil {
        return (nil, err)
    }
    let mutable filtered_ns = ([&NS])::with_capacity(records.length())
    for ns in records {
        if ns == nil {
            continue
        }
        if not is_domain_name(ns.host) {
            continue
        }
        filtered_ns = filtered_ns.appending(ns)
    }
    if records.length() != filtered_ns.length() {
        return (filtered_ns, &DNSError { err: err_malformed_dns_records_detail, name: name })
    }
    return (filtered_ns, nil)
}

// lookup_txt returns the DNS TXT records for the given domain name.
// If a DNS TXT record holds multiple strings, they are concatenated as a
// single string.
// LookupTXT uses `context::background` internally; to specify the context, use
// `Resolver.lookup_txt`.
export function lookup_txt(name: string) -> ([string], Error) {
    return default_resolver.lookup_txt_inner(context::background(), name)
}

// Resolver.lookup_txt returns the DNS TXT records for the given domain name.
// If a DNS TXT record holds multiple strings, they are concatenated as a
// single string.
export function (mutable r: &Resolver).lookup_txt(ctx: context::Context, name: string) -> ([string], Error) {
    return r.lookup_txt_inner(ctx, name)
}

// lookup_addr performs a reverse lookup for the given address, returning a list
// of names mapping to that address.
// The returned names are validated to be properly formatted presentation-format
// domain names. If the response contains invalid names, those records are filtered
// out and an error will be returned alongside the remaining results, if any.
// When using the host C library resolver, at most one result will be
// returned. To bypass the host resolver, use a custom `Resolver`.
// LookupAddr uses `context::background` internally; to specify the context, use
// `Resolver.lookup_addr`.
export function lookup_addr(addr: string) -> ([string], Error) {
    return default_resolver.lookup_addr(context::background(), addr)
}

// Resolver.lookup_addr performs a reverse lookup for the given address, returning a list
// of names mapping to that address.
// The returned names are validated to be properly formatted presentation-format
// domain names. If the response contains invalid names, those records are filtered
// out and an error will be returned alongside the remaining results, if any.
export function (mutable r: &Resolver).lookup_addr(ctx: context::Context, addr: string) -> ([string], Error) {
    let (names, err) = r.lookup_addr_inner(ctx, addr)
    if err != nil {
        return (nil, err)
    }
    let mutable filtered_names = ([string])::with_capacity(names.length())
    for name in names {
        if is_domain_name(name) {
            filtered_names = filtered_names.appending(name)
        }
    }
    if names.length() != filtered_names.length() {
        return (filtered_names, &DNSError { err: err_malformed_dns_records_detail, name: addr })
    }
    return (filtered_names, nil)
}

// err_malformed_dns_records_detail is the DNSError detail which is returned when a Resolver.Lookup...
// method receives DNS records which contain invalid DNS names. This may be returned alongside
// results which have had the malformed records filtered out.
let err_malformed_dns_records_detail = "DNS response contained records which contain invalid names"

// Resolver.dial_inner makes a new connection to the provided server (which must be
// an IP address) with the provided network type, using either r.Dial
// (if both r and r.Dial are non-nil) or else Dialer.DialContext.
function (r: &Resolver).dial_inner(ctx: context::Context, network: string, server: string) -> (Conn, Error) {
    let mutable c: Conn = nil
    let mutable err: Error = nil
    if r != nil and r.dial != nil {
        (c, err) = r.dial(ctx, network, server)
    } else {
        let mutable d = Dialer {}
        (c, err) = d.dial_context(ctx, network, server)
    }
    if err != nil {
        return (nil, map_err(err))
    }
    return (c, nil)
}

// Resolver.go_lookup_srv returns the SRV records for a target name, built either
// from its component service ("sip"), protocol ("tcp"), and name
// ("example.com."), or from name directly (if service and proto are
// both empty).
// In either case, the returned target name ("_sip._tcp.example.com.")
// is also returned on success.
// The records are sorted by weight.
function (mutable r: &Resolver).go_lookup_srv(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&SRV], Error) {
    let mutable target: string = ""
    let mutable srvs: [&SRV] = nil
    let mutable err: Error = nil
    if service == "" and proto == "" {
        target = name
    } else {
        target = "_" + service + "._" + proto + "." + name
    }
    let mutable p = dnsmessage::Parser {}
    let mutable server: string = ""
    (p, server, err) = r.lookup(ctx, target, dnsmessage::TYPE_SRV, nil)
    if err != nil {
        return ("", nil, err)
    }
    let mutable cname = dnsmessage::Name {}
    loop {
        let (h, mutable err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            break
        }
        if err != nil {
            return ("", nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        if h.type != dnsmessage::TYPE_SRV {
            {
                let err = p.skip_answer()
                if err != nil {
                    return ("", nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
                }
            }
            continue
        }
        if cname.length == 0 and h.name.length != 0 {
            cname = h.name
        }
        let mutable srv = dnsmessage::SRVResource {}
        (srv, err) = p.srv_resource()
        if err != nil {
            return ("", nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        srvs = srvs.appending(&SRV { target: srv.target.string(), port: srv.port, priority: srv.priority, weight: srv.weight })
    }
    (srvs as ByPriorityWeight).sort()
    return (cname.string(), srvs, nil)
}

// Resolver.go_lookup_mx returns the MX records for name.
function (mutable r: &Resolver).go_lookup_mx(ctx: context::Context, name: string) -> ([&MX], Error) {
    let (mutable p, server, err) = r.lookup(ctx, name, dnsmessage::TYPE_MX, nil)
    if err != nil {
        return (nil, err)
    }
    let mutable mxs: [&MX] = nil
    loop {
        let (h, mutable err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            break
        }
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        if h.type != dnsmessage::TYPE_MX {
            {
                let err = p.skip_answer()
                if err != nil {
                    return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
                }
            }
            continue
        }
        let mutable mx = dnsmessage::MXResource {}
        (mx, err) = p.mx_resource()
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        mxs = mxs.appending(&MX { host: mx.mx.string(), pref: mx.pref })
    }
    (mxs as ByPref).sort()
    return (mxs, nil)
}

// Resolver.go_lookup_ns returns the NS records for name.
function (mutable r: &Resolver).go_lookup_ns(ctx: context::Context, name: string) -> ([&NS], Error) {
    let (mutable p, server, err) = r.lookup(ctx, name, dnsmessage::TYPE_NS, nil)
    if err != nil {
        return (nil, err)
    }
    let mutable nss: [&NS] = nil
    loop {
        let (h, mutable err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            break
        }
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        if h.type != dnsmessage::TYPE_NS {
            {
                let err = p.skip_answer()
                if err != nil {
                    return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
                }
            }
            continue
        }
        let mutable ns = dnsmessage::NSResource {}
        (ns, err) = p.ns_resource()
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        nss = nss.appending(&NS { host: ns.ns.string() })
    }
    return (nss, nil)
}

// Resolver.go_lookup_txt returns the TXT records from name.
function (mutable r: &Resolver).go_lookup_txt(ctx: context::Context, name: string) -> ([string], Error) {
    let (mutable p, server, err) = r.lookup(ctx, name, dnsmessage::TYPE_TXT, nil)
    if err != nil {
        return (nil, err)
    }
    let mutable txts: [string] = nil
    loop {
        let (h, mutable err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            break
        }
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        if h.type != dnsmessage::TYPE_TXT {
            {
                let err = p.skip_answer()
                if err != nil {
                    return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
                }
            }
            continue
        }
        let mutable txt = dnsmessage::TXTResource {}
        (txt, err) = p.txt_resource()
        if err != nil {
            return (nil, &DNSError { err: "cannot unmarshal DNS message", name: name, server: server })
        }
        let mutable n = 0
        for s in txt.txt {
            n += s.length()
        }
        let mutable txt_join = ([byte])::with_capacity(n)
        for s in txt.txt {
            txt_join = txt_join.extend(s)
        }
        if txts.length() == 0 {
            txts = ([string])::with_capacity(1)
        }
        txts = txts.appending(txt_join as string)
    }
    return (txts, nil)
}

function parse_cname_from_resources(resources: [dnsmessage::Resource]) -> (string, Error) {
    if resources.length() == 0 {
        return ("", errors::new("no CNAME record received"))
    }
    let (c, ok) = try_as<&dnsmessage::CNAMEResource>(resources[0].body)
    if not ok {
        return ("", errors::new("could not parse CNAME record"))
    }
    return (c.cname.string(), nil)
}
