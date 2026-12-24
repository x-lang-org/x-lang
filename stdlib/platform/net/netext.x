// X standard library compatibility layer: extended networking (module netext)
//
// Low-level sockets (including raw and Unix-domain sockets), socket options,
// DNS record lookups (A/AAAA/CNAME/MX/NS/TXT/SRV/PTR) and OS interface
// enumeration.  Complements the higher-level network/net modules.

module netext

import bytes
import errors
import parse
import strings

record NetExtMX {
    preference: integer,
    host: string,
}

record NetExtSRV {
    priority: integer,
    weight: integer,
    port: integer,
    target: string,
}

record NetExtInterface {
    name: string,
    index: integer,
    flags: integer,
    family: string,
    address: string,
    netmask: string,
    broadcast: string,
    mac: string,
    mtu: integer,
}

function netext_parse_int(text: string) -> integer {
    when parse.integer(text) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { return 0 }
    }
}

// ---- DNS record lookups ----

function netext_dns_lookup(name: string, record_type: string) -> Result<[string], Error> {
    let (status, payload) = _runtime_net_dns_lookup(name, record_type)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_lookup_a(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "A")
}

function netext_lookup_aaaa(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "AAAA")
}

function netext_lookup_cname(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "CNAME")
}

function netext_lookup_ns(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "NS")
}

function netext_lookup_ptr(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "PTR")
}

function netext_lookup_txt(name: string) -> Result<[string], Error> {
    return netext_dns_lookup(name, "TXT")
}

function netext_lookup_mx(name: string) -> Result<[NetExtMX], Error> {
    let raw = netext_dns_lookup(name, "MX")
    when raw is {
        Result.ok(value: lines) => {
            let mutable out: [NetExtMX] = []
            for line in lines {
                let parts = strings.split(line, "|")
                if parts.length() >= 2 then {
                    out.push(NetExtMX(preference: netext_parse_int(parts[0]), host: parts[1]))
                }
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function netext_lookup_srv(name: string) -> Result<[NetExtSRV], Error> {
    let raw = netext_dns_lookup(name, "SRV")
    when raw is {
        Result.ok(value: lines) => {
            let mutable out: [NetExtSRV] = []
            for line in lines {
                let parts = strings.split(line, "|")
                if parts.length() >= 4 then {
                    out.push(NetExtSRV(
                        priority: netext_parse_int(parts[0]),
                        weight: netext_parse_int(parts[1]),
                        port: netext_parse_int(parts[2]),
                        target: parts[3]))
                }
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

// ---- generic sockets ----

function netext_socket_open(family: string, kind: string, protocol: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_open(family, kind, protocol)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_close(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_close(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_bind(fd: integer, host: string, port: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_bind(fd, host, port)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_connect(fd: integer, host: string, port: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_connect(fd, host, port)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_listen(fd: integer, backlog: integer = 128) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_listen(fd, backlog)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_accept(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_accept(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_send(fd: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_send(fd, data)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_recv(fd: integer, max_bytes: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_socket_recv(fd, max_bytes)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_sendto(fd: integer, data: Bytes, host: string, port: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_sendto(fd, data, host, port)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, string, integer), Error> {
    let (status, payload) = _runtime_socket_recvfrom(fd, max_bytes)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let (data, host, port) = payload as (Bytes, string, integer)
    return Result.ok(value: (data, host, port))
}

function netext_socket_get_option(fd: integer, level: integer, option: integer, max_length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_socket_get_option(fd, level, option, max_length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_set_option(fd: integer, level: integer, option: integer, value: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_set_option(fd, level, option, value)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_get_option_int(fd: integer, level: string, option: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_get_option_int(fd, level, option)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_set_option_int(fd: integer, level: string, option: string, value: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_set_option_int(fd, level, option, value)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_socket_pair(kind: string) -> Result<[integer], Error> {
    let (status, payload) = _runtime_socket_pair(kind)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

// ---- Unix-domain sockets ----

function netext_unix_socket(kind: string = "stream") -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_socket(kind)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_bind(fd: integer, path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_bind(fd, path)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_connect(fd: integer, path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_connect(fd, path)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_listen(fd: integer, backlog: integer = 128) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_listen(fd, backlog)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_accept(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_accept(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_socketpair(kind: string = "stream") -> Result<[integer], Error> {
    let (status, payload) = _runtime_net_unix_socketpair(kind)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_sendto(fd: integer, data: Bytes, path: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_sendto(fd, data, path)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_unix_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, string), Error> {
    let (status, payload) = _runtime_net_unix_recvfrom(fd, max_bytes)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let (data, path) = payload as (Bytes, string)
    return Result.ok(value: (data, path))
}

// ---- network interfaces ----

function netext_interfaces() -> Result<[NetExtInterface], Error> {
    let (status, payload) = _runtime_net_interfaces()
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let lines = payload as [string]
    let mutable out: [NetExtInterface] = []
    for line in lines {
        let parts = strings.split(line, "|")
        if parts.length() >= 8 then {
            let mutable mtu = 0
            if parts.length() >= 9 then {
                mtu = netext_parse_int(parts[8])
            }
            out.push(NetExtInterface(
                name: parts[0],
                index: netext_parse_int(parts[1]),
                flags: netext_parse_int(parts[2]),
                family: parts[3],
                address: parts[4],
                netmask: parts[5],
                broadcast: parts[6],
                mac: parts[7],
                mtu: mtu))
        }
    }
    return Result.ok(value: out)
}

// ---- socket address / duplication / IO handle export ----

function netext_socket_getsockname(fd: integer) -> Result<(string, integer), Error> {
    let (status, payload) = _runtime_socket_getsockname(fd)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let (host, port) = payload as (string, integer)
    return Result.ok(value: (host, port))
}

function netext_socket_getpeername(fd: integer) -> Result<(string, integer), Error> {
    let (status, payload) = _runtime_socket_getpeername(fd)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let (host, port) = payload as (string, integer)
    return Result.ok(value: (host, port))
}

function netext_socket_address(fd: integer, peer: boolean) -> Result<(string, integer), Error> {
    let (status, payload) = _runtime_socket_address(fd, peer)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    let (host, port) = payload as (string, integer)
    return Result.ok(value: (host, port))
}

function netext_socket_dup(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_dup(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_io_from_fd(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_from_fd(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function netext_io_fd(handle: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_fd(handle)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}
