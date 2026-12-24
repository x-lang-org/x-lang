// X standard library: DNS record lookups and Resolver configuration
// (module netdns)
//
// Complements stdlib/platform/net/net.x with Go net.Resolver-shaped record fields
// (PreferGo, StrictErrors, Dial) and record lookup helpers (LookupMX, LookupNS,
// LookupTXT, LookupSRV, LookupCNAME, LookupAddr).  Record queries are backed
// by the runtime DNS resolver primitive.

module netdns

import bytes
import errors
import lists
import net
import netaddr
import netip
import parse
import strings

record NetfinalResolver {
    prefer_go: boolean,
    strict_errors: boolean,
    dial: Option<function(string, string) -> Result<NetTCPConn, Error>>,
}

function netdns_resolver_new() -> NetfinalResolver {
    return NetfinalResolver(prefer_go: false, strict_errors: false, dial: Option.none)
}

function netdns_default_resolver() -> NetfinalResolver {
    return netdns_resolver_new()
}

function netdns_resolver_prefer_go(resolver: NetfinalResolver) -> boolean {
    return resolver.prefer_go
}

function netdns_resolver_set_prefer_go(mutable resolver: NetfinalResolver, value: boolean) {
    resolver.prefer_go = value
}

function netdns_resolver_strict_errors(resolver: NetfinalResolver) -> boolean {
    return resolver.strict_errors
}

function netdns_resolver_set_strict_errors(mutable resolver: NetfinalResolver, value: boolean) {
    resolver.strict_errors = value
}

function netdns_resolver_dial(resolver: NetfinalResolver) -> Option<function(string, string) -> Result<NetTCPConn, Error>> {
    return resolver.dial
}

function netdns_resolver_set_dial(mutable resolver: NetfinalResolver, dial: Option<function(string, string) -> Result<NetTCPConn, Error>>) {
    resolver.dial = dial
}

function netdns_lookup_raw(name: string, record_type: string) -> Result<[string], Error> {
    let (status, payload) = _runtime_net_dns_lookup(name, record_type)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netdns_invalid_record(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function netdns_parse_u16(text: string, label: string) -> Result<integer, Error> {
    if text.length() == 0 then {
        return Result.error(problem: netdns_invalid_record("lookup: malformed " + label))
    }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: netdns_invalid_record("lookup: malformed " + label))
        }
        value = value * 10 + (code - 48)
        if value > 65535 then {
            return Result.error(problem: netdns_invalid_record("lookup: malformed " + label))
        }
        i += 1
    }
    return Result.ok(value: value)
}

function netdns_lookup_txt(name: string) -> Result<[string], Error> {
    return netdns_lookup_raw(name, "TXT")
}

function netdns_lookup_cname(name: string) -> Result<string, Error> {
    let primary = netdns_lookup_raw(name, "CNAME")
    when primary is {
        Result.ok(value: records) => {
            if records.length() > 0 then {
                return Result.ok(value: records[0])
            }
        }
        Result.error(problem: _) => {}
    }
    // Without a CNAME record the canonical name is the requested name itself
    // provided the name resolves to at least one address.
    let a = netdns_lookup_raw(name, "A")
    when a is {
        Result.ok(value: records) => {
            if records.length() > 0 then {
                return Result.ok(value: name)
            }
        }
        Result.error(problem: _) => {}
    }
    let aaaa = netdns_lookup_raw(name, "AAAA")
    when aaaa is {
        Result.ok(value: records) => {
            if records.length() > 0 then {
                return Result.ok(value: name)
            }
        }
        Result.error(problem: _) => {}
    }
    when primary is {
        Result.error(problem: pe) => { return Result.error(problem: pe) }
        Result.ok(value: _) => {}
    }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "lookup " + name + ": no such host"))
}

function netdns_lookup_ns(name: string) -> Result<[NetNS], Error> {
    when netdns_lookup_raw(name, "NS") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: records) => {
            let mutable result: [NetNS] = []
            let mutable i = 0
            while i < records.length() {
                result.push(NetNS(host: records[i]))
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function netdns_lookup_mx(name: string) -> Result<[NetMX], Error> {
    when netdns_lookup_raw(name, "MX") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: records) => {
            let mutable result: [NetMX] = []
            let mutable i = 0
            while i < records.length() {
                let parts = strings.split(records[i], "|")
                if parts.length() != 2 then {
                    return Result.error(problem: netdns_invalid_record("lookup " + name + ": malformed MX record"))
                }
                when netdns_parse_u16(parts[0], "MX preference") is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pref) => {
                        if parts[1].length() == 0 then {
                            return Result.error(problem: netdns_invalid_record("lookup " + name + ": malformed MX host"))
                        }
                        let entry = NetMX(host: parts[1], pref: pref)
                        let mutable pos = result.length()
                        let mutable j = 0
                        let mutable placed = false
                        while j < result.length() and not placed {
                            if pref < result[j].pref then {
                                pos = j
                                placed = true
                            }
                            j += 1
                        }
                        lists.insert(result, pos, entry)
                    }
                }
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function netdns_lookup_srv(service: string, proto: string, name: string) -> Result<[NetSRV], Error> {
    let mutable query = name
    if service.length() > 0 or proto.length() > 0 then {
        query = "_" + service + "._" + proto + "." + name
    }
    when netdns_lookup_raw(query, "SRV") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: records) => {
            let mutable result: [NetSRV] = []
            let mutable i = 0
            while i < records.length() {
                let parts = strings.split(records[i], "|")
                if parts.length() != 4 then {
                    return Result.error(problem: netdns_invalid_record("lookup " + query + ": malformed SRV record"))
                }
                let mutable priority = 0
                let mutable weight = 0
                let mutable port = 0
                when netdns_parse_u16(parts[0], "SRV priority") is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: n) => { priority = n }
                }
                when netdns_parse_u16(parts[1], "SRV weight") is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: n) => { weight = n }
                }
                when netdns_parse_u16(parts[2], "SRV port") is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: n) => { port = n }
                }
                if parts[3].length() == 0 then {
                    return Result.error(problem: netdns_invalid_record("lookup " + query + ": malformed SRV target"))
                }
                result.push(NetSRV(target: parts[3], port: port, priority: priority, weight: weight))
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function netdns_reverse_name(addr: string) -> Result<string, Error> {
    let parsed = netip.parse_addr(addr)
    let mutable ip: IpAddress = net.ipv4_zero().address
    when parsed is {
        Result.error(problem: e) => {
            return Result.error(problem: netdns_invalid_record("lookup " + addr + ": invalid IP address"))
        }
        Result.ok(value: value) => { ip = value }
    }
    if netip.addr_zone(ip).length() > 0 then {
        return Result.error(problem: netdns_invalid_record("lookup " + addr + ": invalid IP address"))
    }
    let mutable octets = netip.addr_as_slice(ip)
    if netip.addr_is4_in6(ip) then {
        let unmap = netip.addr_unmap(ip)
        octets = netip.addr_as_slice(unmap)
    }
    if bytes.length(octets) == 4 then {
        let o0 = _runtime_bytes_get(octets, 0) & 255
        let o1 = _runtime_bytes_get(octets, 1) & 255
        let o2 = _runtime_bytes_get(octets, 2) & 255
        let o3 = _runtime_bytes_get(octets, 3) & 255
        return Result.ok(value: string(o3) + "." + string(o2) + "." + string(o1) + "." + string(o0) + ".in-addr.arpa")
    }
    if bytes.length(octets) == 16 then {
        let digits = "0123456789abcdef"
        let mutable sb = new_string_builder()
        let mutable i = 15
        while i >= 0 {
            let value = _runtime_bytes_get(octets, i) & 255
            sb.append_char(digits[value & 15])
            sb.append_char('.')
            sb.append_char(digits[(value >> 4) & 15])
            sb.append_char('.')
            i -= 1
        }
        return Result.ok(value: sb.to_string() + "ip6.arpa")
    }
    return Result.error(problem: netdns_invalid_record("lookup " + addr + ": invalid IP address"))
}

function netdns_lookup_addr(addr: string) -> Result<[string], Error> {
    when netdns_reverse_name(addr) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: reverse) => {
            return netdns_lookup_raw(reverse, "PTR")
        }
    }
}

function netdns_resolver_lookup_mx(resolver: NetfinalResolver, name: string) -> Result<[NetMX], Error> {
    return netdns_lookup_mx(name)
}

function netdns_resolver_lookup_ns(resolver: NetfinalResolver, name: string) -> Result<[NetNS], Error> {
    return netdns_lookup_ns(name)
}

function netdns_resolver_lookup_txt(resolver: NetfinalResolver, name: string) -> Result<[string], Error> {
    return netdns_lookup_txt(name)
}

function netdns_resolver_lookup_srv(resolver: NetfinalResolver, service: string, proto: string, name: string) -> Result<[NetSRV], Error> {
    return netdns_lookup_srv(service, proto, name)
}

function netdns_resolver_lookup_cname(resolver: NetfinalResolver, name: string) -> Result<string, Error> {
    return netdns_lookup_cname(name)
}

function netdns_resolver_lookup_addr(resolver: NetfinalResolver, addr: string) -> Result<[string], Error> {
    return netdns_lookup_addr(addr)
}

function netdns_resolver_lookup_host(resolver: NetfinalResolver, host: string) -> Result<[string], Error> {
    if host.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "lookup : no such host"))
    }
    when netip.parse_addr(host) is {
        Result.ok(value: ip) => {
            let mutable literal: [string] = []
            literal.push(host)
            return Result.ok(value: literal)
        }
        Result.error(problem: _) => { }
    }
    let mutable result: [string] = []
    let a = netdns_lookup_raw(host, "A")
    let mutable last_error: Error = errors.new(kind: ErrorKind.not_found, message: "lookup " + host + ": no such host")
    let mutable failed = false
    when a is {
        Result.ok(value: records) => {
            let mutable i = 0
            while i < records.length() {
                result.push(records[i])
                i += 1
            }
        }
        Result.error(problem: e) => {
            failed = true
            last_error = e
        }
    }
    let aaaa = netdns_lookup_raw(host, "AAAA")
    when aaaa is {
        Result.ok(value: records) => {
            let mutable i = 0
            while i < records.length() {
                result.push(records[i])
                i += 1
            }
        }
        Result.error(problem: e) => {
            if failed then { last_error = e }
        }
    }
    if result.length() > 0 then { return Result.ok(value: result) }
    return Result.error(problem: last_error)
}

function netdns_resolver_lookup_ip(resolver: NetfinalResolver, host: string) -> Result<[NetIP], Error> {
    if host.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "lookup : no such host"))
    }
    when netip.parse_addr(host) is {
        Result.ok(value: ip) => {
            let clean = netip.addr_with_zone(ip, "")
            let mutable literal: [NetIP] = []
            literal.push(NetIP(address: clean))
            return Result.ok(value: literal)
        }
        Result.error(problem: _) => {}
    }
    let hosts = netdns_resolver_lookup_host(resolver, host)
    when hosts is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => {
            let mutable result: [NetIP] = []
            let mutable i = 0
            while i < list.length() {
                when net.parse_ip(list[i]) is {
                    Result.ok(value: ip) => { result.push(ip) }
                    Result.error(problem: _) => {}
                }
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}
