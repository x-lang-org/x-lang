module std.platform.socket

// Winsock declarations for `std.net`.
//
// This file is separate from `platform/c.x` on purpose: xllvm emits every
// declared `external "c"` into the link even when the call is unused, so
// putting `socket`/`WSAStartup` in `platform/c.x` would force `-lws2_32` onto
// every package that imports the C bridge.  Only `std.net` imports this
// module, and only net programs link the library (`--cc "... -lws2_32"`,
// which `xllvm/tests/stdlib/run_stdlib.py` adds for `net_*` tests).
//
// All functions here are thin, typed wrappers: the exported names are
// `socket_*`, take and return `integer` (host order) or `*()`, and normalise
// Winsock's return conventions where that helps the caller.

import std.platform.c

// ---- startup / errors ------------------------------------------------------

external "c" function WSAStartup(version: c_int, data: *()) -> c_int
external "c" function WSACleanup() -> c_int
external "c" function WSAGetLastError() -> c_int

// socket_startup initialises Winsock 2.2.  It returns 0 on success and the
// Winsock error code otherwise (Go's `net` treats any nonzero as fatal).
export function socket_startup() -> integer {
    let data = c_calloc(1, 512)
    let rc = WSAStartup(514 as c_int, data) as integer
    c_free(data)
    return rc
}

export function socket_cleanup() -> integer {
    return WSACleanup() as integer
}

export function socket_last_error() -> integer {
    return WSAGetLastError() as integer
}

// ---- sockets ---------------------------------------------------------------

external "c" function socket(af: c_int, kind: c_int, proto: c_int) -> *()
external "c" function closesocket(s: *()) -> c_int
external "c" function bind(s: *(), name: *(), name_length: c_int) -> c_int
external "c" function listen(s: *(), backlog: c_int) -> c_int
external "c" function accept(s: *(), name: *(), name_length: *()) -> *()
external "c" function connect(s: *(), name: *(), name_length: c_int) -> c_int
external "c" function send(s: *(), buffer: *(), count: c_int, flags: c_int) -> c_int
external "c" function recv(s: *(), buffer: *(), count: c_int, flags: c_int) -> c_int
external "c" function shutdown(s: *(), how: c_int) -> c_int
external "c" function getsockname(s: *(), name: *(), name_length: *()) -> c_int
external "c" function getpeername(s: *(), name: *(), name_length: *()) -> c_int
external "c" function gethostname(name: *(), name_length: c_int) -> c_int
external "c" function htons(value: c_int) -> c_int
external "c" function ntohs(value: c_int) -> c_int
external "c" function inet_addr(text: string) -> c_int
external "c" function inet_ntoa(address: c_int) -> *()

// AF_INET 2, SOCK_STREAM 1, SOCK_DGRAM 2, IPPROTO_TCP 6, IPPROTO_UDP 17.
export function socket_tcp() -> *() {
    return socket(2 as c_int, 1 as c_int, 6 as c_int)
}

export function socket_udp() -> *() {
    return socket(2 as c_int, 2 as c_int, 17 as c_int)
}

export function socket_close(s: *()) -> integer {
    return closesocket(s) as integer
}

export function socket_bind(s: *(), address: *()) -> integer {
    return bind(s, address, 16 as c_int) as integer
}

export function socket_listen(s: *(), backlog: integer) -> integer {
    return listen(s, backlog as c_int) as integer
}

// socket_accept waits for one connection and returns the accepted socket, or
// null.  The peer address is discarded; use socket_peer_port on the result.
export function socket_accept(s: *()) -> *() {
    return accept(s, null, null)
}

export function socket_connect(s: *(), address: *()) -> integer {
    return connect(s, address, 16 as c_int) as integer
}

export function socket_send(s: *(), buffer: *(), count: integer) -> integer {
    return send(s, buffer, count as c_int, 0 as c_int) as integer
}

export function socket_recv(s: *(), buffer: *(), count: integer) -> integer {
    return recv(s, buffer, count as c_int, 0 as c_int) as integer
}

// socket_shutdown_write sends the FIN that makes the peer's recv return 0;
// shutdown 1 = SD_SEND, 2 = SD_BOTH.
export function socket_shutdown_write(s: *()) -> integer {
    return shutdown(s, 1 as c_int) as integer
}

export function socket_shutdown_both(s: *()) -> integer {
    return shutdown(s, 2 as c_int) as integer
}

// ---- sockaddr_in -----------------------------------------------------------
//
// A `sockaddr_in` is 16 bytes: family (2 bytes, little-endian 2 for AF_INET),
// port (2 bytes, big-endian), address (4 bytes, network order), zero padding.
// `address` here is an opaque 16-byte buffer allocated with c.calloc; these
// helpers are the only place that touches its layout.

// socket_set_addr fills `address` with 127.0.0.1-style IPv4 and a host-order
// port.  `ip` is host order: 0x7F000001 is 127.0.0.1, 0 is 0.0.0.0.
export function socket_set_addr(address: *(), ip: integer, port: integer) -> unit {
    c_memset(address, 0, 16)
    let cell = socket_cell()
    cell.value = 2
    c_memcpy(address, cell as *(), 2)
    cell.value = ((port & 0xFF) << 8) | ((port >> 8) & 0xFF)
    c_memcpy(((address as integer) + 2) as *(), cell as *(), 2)
    cell.value = ((ip & 0xFF) << 24) | ((ip & 0xFF00) << 8) | ((ip >> 8) & 0xFF00) | ((ip >> 24) & 0xFF)
    c_memcpy(((address as integer) + 4) as *(), cell as *(), 4)
}

// socket_addr_port returns the port in host order.
export function socket_addr_port(address: *()) -> integer {
    let cell = socket_cell()
    c_memcpy(cell as *(), ((address as integer) + 2) as *(), 2)
    let be = cell.value & 0xFFFF
    return ((be & 0xFF) << 8) | ((be >> 8) & 0xFF)
}

// socket_addr_ip returns the address in host order (127.0.0.1 → 0x7F000001).
export function socket_addr_ip(address: *()) -> integer {
    let cell = socket_cell()
    c_memcpy(cell as *(), ((address as integer) + 4) as *(), 4)
    let v = cell.value & 0xFFFFFFFF
    return ((v & 0xFF) << 24) | ((v & 0xFF00) << 8) | ((v >> 8) & 0xFF00) | ((v >> 24) & 0xFF)
}

// socket_bound_port reports the port `s` is bound to (getsockname), or -1.
export function socket_bound_port(s: *()) -> integer {
    let address = c_calloc(1, 16)
    let length = socket_cell()
    length.value = 16
    let rc = getsockname(s, address, length as *()) as integer
    if rc != 0 {
        c_free(address)
        return -1
    }
    let port = socket_addr_port(address)
    c_free(address)
    return port
}

// socket_peer_port reports the remote port of a connected socket, or -1.
export function socket_peer_port(s: *()) -> integer {
    let address = c_calloc(1, 16)
    let length = socket_cell()
    length.value = 16
    let rc = getpeername(s, address, length as *()) as integer
    if rc != 0 {
        c_free(address)
        return -1
    }
    let port = socket_addr_port(address)
    c_free(address)
    return port
}

// socket_parse_ip parses "127.0.0.1" into host order, or -1 when invalid.
export function socket_parse_ip(text: string) -> integer {
    let value = inet_addr(text) as integer
    if value == -1 { return -1 }
    return ((value & 0xFF) << 24) | ((value & 0xFF00) << 8) | ((value >> 8) & 0xFF00) | ((value >> 24) & 0xFF)
}

// socket_ip_string formats a host-order IPv4 address as "a.b.c.d".
export function socket_ip_string(ip: integer) -> string {
    let network = ((ip & 0xFF) << 24) | ((ip & 0xFF00) << 8) | ((ip >> 8) & 0xFF00) | ((ip >> 24) & 0xFF)
    let p = inet_ntoa(network as c_int)
    if (p as integer) == 0 { return "" }
    return ((p as integer) as *()) as string
}

// socket_host_name writes the local host name into `buffer` (NUL-terminated).
export function socket_host_name(buffer: *(), size: integer) -> integer {
    return gethostname(buffer, size as c_int) as integer
}

// socket_byte_order gives net's own conversions without exposing `c_int`:
// to_network_short(port) then back with from_network_short.
export function socket_to_network_short(value: integer) -> integer {
    return htons(value as c_int) as integer
}

export function socket_from_network_short(value: integer) -> integer {
    return ntohs(value as c_int) as integer
}

// ---- helpers ---------------------------------------------------------------

// socket_cell is the one-integer scratch class used for 2- and 4-byte memcpy
// windows (a `[integer]` array is not a contiguous byte buffer; see
// PROBE.md).
class socket_cell {
    public let mutable value: integer
    public new() { this.value = 0 }
}

export function socket_new_cell() -> socket_cell {
    return socket_cell()
}

export function socket_cell_value(cell: socket_cell) -> integer {
    return cell.value
}

export function socket_set_cell_value(cell: socket_cell, value: integer) -> unit {
    cell.value = value
}
