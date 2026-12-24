// X standard library compatibility layer: Go syscall Windows networking APIs
// (module gowinnet)
//
// Genuine Winsock2, mswsock, iphlpapi and syscall address helpers backed by
// gowinffi raw calls and native memory.  Includes socket startup/cleanup,
// socket options, sockaddr conversion, ConnectEx/AcceptEx/TransmitFile,
// protocol enumeration, adapter/interface queries and RawConn wrappers.

module gowinnet

import bytes
import errors
import format
import gowinffi
import strings
import syscall
import utf8

record GowinWSAData {
    version: integer,
    highversion: integer,
    description: string,
    systemstatus: string,
    maxsockets: integer,
    maxudpdg: integer,
    vendorinfo: integer,
}

record GowinIpAddrString {
    ip_address: string,
    ip_mask: string,
    context: integer,
}

record GowinIpAdapterInfo {
    comboindex: integer,
    adaptername: string,
    description: string,
    addresslength: integer,
    address: Bytes,
    index: integer,
    type_field: integer,
    dhcpenabled: boolean,
    current_ip: string,
    ip_addresses: [GowinIpAddrString],
    gateway_list: [GowinIpAddrString],
    dhcp_server: [GowinIpAddrString],
    have_wins: boolean,
    primary_wins: [GowinIpAddrString],
    secondary_wins: [GowinIpAddrString],
    lease_obtained: integer,
    lease_expires: integer,
}

record GowinMibIfRow {
    name: string,
    index: integer,
    type_field: integer,
    mtu: integer,
    speed: integer,
    physaddrlen: integer,
    physaddr: Bytes,
    adminstatus: integer,
    operstatus: integer,
    lastchange: integer,
    inoctets: integer,
    inucastpkts: integer,
    innucastpkts: integer,
    indiscards: integer,
    inerrors: integer,
    inunknownprotos: integer,
    outoctets: integer,
    outucastpkts: integer,
    outnucastpkts: integer,
    outdiscards: integer,
    outerrors: integer,
    outqlen: integer,
    descrlen: integer,
    descr: string,
}

record GowinProtocolChain {
    chainlen: integer,
    chainentries: [integer],
}

record GowinProtocolInfo {
    serviceflags1: integer,
    serviceflags2: integer,
    serviceflags3: integer,
    serviceflags4: integer,
    providerflags: integer,
    providerid: GUID,
    catalogentryid: integer,
    protocolchain: GowinProtocolChain,
    version: integer,
    addressfamily: integer,
    maxsockaddr: integer,
    minsockaddr: integer,
    sockettype: integer,
    protocol: integer,
    protocolmaxoffset: integer,
    networkbyteorder: integer,
    securityscheme: integer,
    messagesize: integer,
    providerreserved: integer,
    protocolname: string,
}

record GowinProtoent {
    name: string,
    aliases: [string],
    proto: integer,
}

record GowinServent {
    name: string,
    aliases: [string],
    proto: string,
    port: integer,
}

record RawConn {
    handle: integer,
    network: string,

    function control(self, callback: function(integer) -> unit) -> Result<unit, Error> {
        if self.handle <= 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_state,
                message: "raw connection is closed",
                code: 6))
        }
        callback(self.handle)
        return Result.ok(value: ())
    }

    function read(self, callback: function(integer) -> boolean) -> Result<unit, Error> {
        if self.handle <= 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_state,
                message: "raw connection is closed",
                code: 6))
        }
        let mutable done = false
        while not done {
            done = callback(self.handle)
        }
        return Result.ok(value: ())
    }

    function write(self, callback: function(integer) -> boolean) -> Result<unit, Error> {
        if self.handle <= 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_state,
                message: "raw connection is closed",
                code: 6))
        }
        let mutable done = false
        while not done {
            done = callback(self.handle)
        }
        return Result.ok(value: ())
    }
}

record Conn {
    raw: RawConn,

    function syscall_conn(self) -> Result<RawConn, Error> {
        return Result.ok(value: self.raw)
    }
}

choice Sockaddr {
    inet4(value: SockaddrInet4),
    inet6(value: SockaddrInet6),
    unix(value: SockaddrUnix),
}

record GowinNetState {
    disable_ipv6: boolean,
    wsa_refs: integer,
}

constant GOWINNET_STATE = GowinNetState(disable_ipv6: false, wsa_refs: 0)

// ---- state helpers ---------------------------------------------------------

function gowinnet_state_set_disable_ipv6(mutable state: GowinNetState, value: boolean) {
    state.disable_ipv6 = value
}

function gowinnet_state_add_ref(mutable state: GowinNetState) {
    state.wsa_refs += 1
}

function gowinnet_state_sub_ref(mutable state: GowinNetState) {
    if state.wsa_refs > 0 then {
        state.wsa_refs -= 1
    }
}

function gowinnet_state_refs() -> integer {
    return GOWINNET_STATE.wsa_refs
}

function gowinnet_wsa_refs() -> integer {
    return GOWINNET_STATE.wsa_refs
}

function gowinnet_socket_disable_ipv6() -> boolean {
    return GOWINNET_STATE.disable_ipv6
}

function gowinnet_set_socket_disable_ipv6(value: boolean) {
    gowinnet_state_set_disable_ipv6(GOWINNET_STATE, value)
}

// ---- Winsock helpers -------------------------------------------------------

function gowinnet_wsai_connectex() -> GUID {
    let data = bytes.new(8)
    bytes.append(data, 142)
    bytes.append(data, 233)
    bytes.append(data, 118)
    bytes.append(data, 229)
    bytes.append(data, 140)
    bytes.append(data, 116)
    bytes.append(data, 6)
    bytes.append(data, 62)
    return GUID(data1: 631375801, data2: 56819, data3: 18016, data4: data)
}

function gowinnet_is_socket_error(value: integer) -> boolean {
    return (value & 4294967295) == 4294967295
}

function gowinnet_wsa_last_error() -> integer {
    let found = gowinffi.api("ws2_32.dll", "WSAGetLastError")
    when found is {
        Result.ok(value: proc) => {
            let result = gowinffi.call_raw(proc, [])
            return result.r1 & 4294967295
        }
        Result.error(problem: _) => { return 0 }
    }
    return 0
}

function gowinnet_wsa_error(code: integer) -> Error {
    let mutable kind = ErrorKind.other
    let mutable message = "winsock error {code}"
    if code == 10004 then {
        kind = ErrorKind.interrupted
        message = "Interrupted function call."
    } else if code == 10013 then {
        kind = ErrorKind.permission_denied
        message = "Permission denied."
    } else if code == 10022 then {
        kind = ErrorKind.invalid_input
        message = "Invalid argument."
    } else if code == 10035 then {
        kind = ErrorKind.would_block
        message = "A non-blocking socket operation could not be completed immediately."
    } else if code == 10038 then {
        kind = ErrorKind.invalid_input
        message = "Socket operation on non-socket."
    } else if code == 10047 then {
        kind = ErrorKind.unsupported
        message = "Address family not supported by protocol family."
    } else if code == 10048 then {
        kind = ErrorKind.already_exists
        message = "Only one usage of each socket address is normally permitted."
    } else if code == 10049 then {
        kind = ErrorKind.not_found
        message = "Cannot assign requested address."
    } else if code == 10053 then {
        kind = ErrorKind.io_failure
        message = "Software caused connection abort."
    } else if code == 10054 then {
        kind = ErrorKind.io_failure
        message = "Connection reset by peer."
    } else if code == 10055 then {
        kind = ErrorKind.io_failure
        message = "No buffer space available."
    } else if code == 10056 then {
        kind = ErrorKind.invalid_state
        message = "Socket is already connected."
    } else if code == 10057 then {
        kind = ErrorKind.invalid_state
        message = "Socket is not connected."
    } else if code == 10060 then {
        kind = ErrorKind.io_failure
        message = "A connection attempt failed because the connected party did not properly respond."
    } else if code == 10061 then {
        kind = ErrorKind.io_failure
        message = "No connection could be made because the target machine actively refused it."
    } else if code == 10064 then {
        kind = ErrorKind.not_found
        message = "Host is down."
    } else if code == 10065 then {
        kind = ErrorKind.not_found
        message = "No route to host."
    } else if code == 10093 then {
        kind = ErrorKind.invalid_state
        message = "Either the application has not called WSAStartup, or WSAStartup failed."
    } else if code == 11001 then {
        kind = ErrorKind.not_found
        message = "Host not found."
    } else if code == 11004 then {
        kind = ErrorKind.not_found
        message = "Valid name, no data record of requested type."
    } else {
        return gowinffi.win_error_code(code)
    }
    return errors.new(kind: kind, message: message, code: code)
}

function gowinnet_wide_units(pointer: integer, max_units: integer) -> integer {
    let mutable units = 0
    while units < max_units {
        if gowinffi.read_u16(pointer, units * 2) == 0 then { return units }
        units += 1
    }
    return units
}

function gowinnet_ensure_started() -> Result<unit, Error> {
    if GOWINNET_STATE.wsa_refs > 0 then { return Result.ok(value: ()) }
    let started = gowinnet_wsa_startup_impl(514)
    when started is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinnet_wsa_error(10093))
}

// ---- WSAStartup / WSACleanup ----------------------------------------------

function gowinnet_wsa_startup_impl(version_requested: integer) -> Result<GowinWSAData, Error> {
    let found = gowinffi.api("ws2_32.dll", "WSAStartup")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(408)
    let result = gowinffi.call_raw(address, [version_requested, buffer])
    let rc = result.r1 & 4294967295
    if rc != 0 then {
        _runtime_mem_free(buffer)
        return Result.error(problem: gowinnet_wsa_error(rc))
    }
    let info = GowinWSAData(
        version: gowinffi.read_u16(buffer, 0),
        highversion: gowinffi.read_u16(buffer, 2),
        description: gowinffi.read_cstr_fixed(buffer + 16, 257),
        systemstatus: gowinffi.read_cstr_fixed(buffer + 273, 129),
        maxsockets: gowinffi.read_u16(buffer, 4),
        maxudpdg: gowinffi.read_u16(buffer, 6),
        vendorinfo: gowinffi.read_pointer(buffer, 8))
    _runtime_mem_free(buffer)
    gowinnet_state_add_ref(GOWINNET_STATE)
    return Result.ok(value: info)
}

function gowinnet_wsa_startup(version_requested: integer) -> Result<GowinWSAData, Error> {
    return gowinnet_wsa_startup_impl(version_requested)
}

function gowinnet_wsacleanup() -> Result<unit, Error> {
    let found = gowinffi.api("ws2_32.dll", "WSACleanup")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [])
    let err = gowinnet_wsa_last_error()
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    gowinnet_state_sub_ref(GOWINNET_STATE)
    return Result.ok(value: ())
}

// ---- sockaddr conversions --------------------------------------------------

function gowinnet_u16_be(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset + 1 >= bytes.length(data) then { return 0 }
    let hi = _runtime_bytes_get(data, offset)
    let lo = _runtime_bytes_get(data, offset + 1)
    return (hi << 8) | lo
}

function gowinnet_sockaddr_to_raw(sa: Sockaddr) -> Result<(Bytes, integer), Error> {
    when sa is {
        Sockaddr.inet4(value: inet4) => {
            if bytes.length(inet4.addr) != 4 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "SockaddrInet4.Addr must be 4 bytes",
                    code: SYSCALL_EINVAL))
            }
            if inet4.port < 0 or inet4.port > 65535 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "SockaddrInet4.Port out of range",
                    code: SYSCALL_EINVAL))
            }
            let raw = bytes.new(16)
            bytes.append(raw, 2)
            bytes.append(raw, 0)
            bytes.append(raw, (inet4.port >> 8) & 255)
            bytes.append(raw, inet4.port & 255)
            bytes.append_bytes(raw, inet4.addr)
            let mutable i = 0
            while i < 8 {
                bytes.append(raw, 0)
                i += 1
            }
            return Result.ok(value: (raw, 16))
        }
        Sockaddr.inet6(value: inet6) => {
            if bytes.length(inet6.addr) != 16 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "SockaddrInet6.Addr must be 16 bytes",
                    code: SYSCALL_EINVAL))
            }
            if inet6.port < 0 or inet6.port > 65535 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "SockaddrInet6.Port out of range",
                    code: SYSCALL_EINVAL))
            }
            let raw = bytes.new(28)
            bytes.append(raw, 23)
            bytes.append(raw, 0)
            bytes.append(raw, (inet6.port >> 8) & 255)
            bytes.append(raw, inet6.port & 255)
            let mutable i = 0
            while i < 4 {
                bytes.append(raw, 0)
                i += 1
            }
            bytes.append_bytes(raw, inet6.addr)
            let zone = inet6.zoneid
            bytes.append(raw, zone & 255)
            bytes.append(raw, (zone >> 8) & 255)
            bytes.append(raw, (zone >> 16) & 255)
            bytes.append(raw, (zone >> 24) & 255)
            return Result.ok(value: (raw, 28))
        }
        Sockaddr.unix(value: unix) => {
            let encoded = bytes.from_string(unix.name)
            if bytes.length(encoded) > 107 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "SockaddrUnix.Name is too long",
                    code: SYSCALL_EINVAL))
            }
            let raw = bytes.new(110)
            bytes.append(raw, 1)
            bytes.append(raw, 0)
            bytes.append_bytes(raw, encoded)
            let mutable i = bytes.length(encoded)
            while i < 108 {
                bytes.append(raw, 0)
                i += 1
            }
            return Result.ok(value: (raw, 110))
        }
    }
    return Result.error(problem: gowinnet_wsa_error(10047))
}

function gowinnet_parse_sockaddr(data: Bytes) -> Result<Sockaddr, Error> {
    if bytes.length(data) < 2 then {
        return Result.error(problem: gowinnet_wsa_error(10022))
    }
    let family = _runtime_bytes_get(data, 0) | (_runtime_bytes_get(data, 1) << 8)
    if family == 2 then {
        if bytes.length(data) < 8 then {
            return Result.error(problem: gowinnet_wsa_error(10022))
        }
        let port = gowinnet_u16_be(data, 2)
        let addr = bytes.slice(data, 4, 8)
        return Result.ok(value: Sockaddr.inet4(value: SockaddrInet4(port: port, addr: addr)))
    }
    if family == 23 then {
        if bytes.length(data) < 28 then {
            return Result.error(problem: gowinnet_wsa_error(10022))
        }
        let port = gowinnet_u16_be(data, 2)
        let addr = bytes.slice(data, 8, 24)
        let b0 = _runtime_bytes_get(data, 24)
        let b1 = _runtime_bytes_get(data, 25)
        let b2 = _runtime_bytes_get(data, 26)
        let b3 = _runtime_bytes_get(data, 27)
        let zone = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
        return Result.ok(value: Sockaddr.inet6(value: SockaddrInet6(port: port, zoneid: zone, addr: addr)))
    }
    if family == 1 then {
        let count = bytes.length(data)
        let mutable path = bytes.new()
        let mutable limit = 110
        if count < 110 then { limit = count }
        if limit > 2 then {
            if _runtime_bytes_get(data, 2) == 0 then {
                // Abstract Unix-domain socket: rewrite the leading NUL as '@'
                // and keep scanning until the next NUL or the path end.
                bytes.append(path, 64)
                let mutable index = 3
                while index < limit and _runtime_bytes_get(data, index) != 0 {
                    bytes.append(path, _runtime_bytes_get(data, index))
                    index += 1
                }
            } else {
                let mutable index = 2
                while index < limit and _runtime_bytes_get(data, index) != 0 {
                    bytes.append(path, _runtime_bytes_get(data, index))
                    index += 1
                }
            }
        }
        let name = utf8.to_valid_string(path)
        return Result.ok(value: Sockaddr.unix(value: SockaddrUnix(name: name)))
    }
    return Result.error(problem: gowinnet_wsa_error(10047))
}

function gowinnet_raw_sockaddr_any_sockaddr(rsa: RawSockaddrAny) -> Result<Sockaddr, Error> {
    let raw = bytes.new()
    let family = rsa.addr.family
    bytes.append(raw, family & 255)
    bytes.append(raw, (family >> 8) & 255)
    bytes.append_bytes(raw, rsa.addr.data)
    bytes.append_bytes(raw, rsa.pad)
    return gowinnet_parse_sockaddr(raw)
}

// ---- sockets ---------------------------------------------------------------

function gowinnet_socket(domain: integer, typ: integer, proto: integer) -> Result<integer, Error> {
    if domain == 23 and GOWINNET_STATE.disable_ipv6 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "IPv6 sockets are disabled",
            code: SYSCALL_EAFNOSUPPORT))
    }
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "socket")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [domain, typ, proto])
    let fd = result.r1
    if fd == -1 then {
        return Result.error(problem: gowinnet_wsa_error(gowinnet_wsa_last_error()))
    }
    return Result.ok(value: fd)
}

function gowinnet_closesocket(fd: integer) -> Result<unit, Error> {
    let found = gowinffi.api("ws2_32.dll", "closesocket")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [fd])
    let err = gowinnet_wsa_last_error()
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: ())
}

function gowinnet_bind(fd: integer, sa: Sockaddr) -> Result<unit, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let raw = gowinnet_sockaddr_to_raw(sa)
    let mutable data = bytes.new()
    let mutable length = 0
    when raw is {
        Result.ok(value: pair) => {
            let (encoded, len) = pair
            data = encoded
            length = len
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "bind")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(length)
    _runtime_mem_write(buffer, data)
    let result = gowinffi.call_raw(address, [fd, buffer, length])
    let err = gowinnet_wsa_last_error()
    _runtime_mem_free(buffer)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: ())
}

function gowinnet_connect(fd: integer, sa: Sockaddr) -> Result<unit, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let raw = gowinnet_sockaddr_to_raw(sa)
    let mutable data = bytes.new()
    let mutable length = 0
    when raw is {
        Result.ok(value: pair) => {
            let (encoded, len) = pair
            data = encoded
            length = len
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "connect")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(length)
    _runtime_mem_write(buffer, data)
    let result = gowinffi.call_raw(address, [fd, buffer, length])
    let err = gowinnet_wsa_last_error()
    _runtime_mem_free(buffer)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: ())
}

function gowinnet_listen(fd: integer, backlog: integer) -> Result<unit, Error> {
    let found = gowinffi.api("ws2_32.dll", "listen")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [fd, backlog])
    let err = gowinnet_wsa_last_error()
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: ())
}

function gowinnet_accept(fd: integer) -> Result<integer, Error> {
    let found = gowinffi.api("ws2_32.dll", "accept")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [fd, 0, 0])
    if result.r1 == -1 then {
        return Result.error(problem: gowinnet_wsa_error(gowinnet_wsa_last_error()))
    }
    return Result.ok(value: result.r1)
}

function gowinnet_getsockname(fd: integer) -> Result<Sockaddr, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "getsockname")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(128)
    let len_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(len_ptr, 0, 128)
    let result = gowinffi.call_raw(address, [fd, buffer, len_ptr])
    let err = gowinnet_wsa_last_error()
    let length = gowinffi.read_u32(len_ptr, 0)
    let mutable data = bytes.new()
    if not gowinnet_is_socket_error(result.r1) then {
        let mutable actual = length
        if actual > 128 then { actual = 128 }
        data = gowinffi.read_bytes(buffer, actual)
    }
    _runtime_mem_free(buffer)
    _runtime_mem_free(len_ptr)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return gowinnet_parse_sockaddr(data)
}

function gowinnet_getpeername(fd: integer) -> Result<Sockaddr, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "getpeername")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(128)
    let len_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(len_ptr, 0, 128)
    let result = gowinffi.call_raw(address, [fd, buffer, len_ptr])
    let err = gowinnet_wsa_last_error()
    let length = gowinffi.read_u32(len_ptr, 0)
    let mutable data = bytes.new()
    if not gowinnet_is_socket_error(result.r1) then {
        let mutable actual = length
        if actual > 128 then { actual = 128 }
        data = gowinffi.read_bytes(buffer, actual)
    }
    _runtime_mem_free(buffer)
    _runtime_mem_free(len_ptr)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return gowinnet_parse_sockaddr(data)
}

function gowinnet_getsockopt(fd: integer, level: integer, optname: integer, max_len: integer) -> Result<Bytes, Error> {
    if max_len <= 0 or max_len > 1048576 then {
        return Result.error(problem: gowinnet_wsa_error(10022))
    }
    let found = gowinffi.api("ws2_32.dll", "getsockopt")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(max_len)
    let len_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(len_ptr, 0, max_len)
    let result = gowinffi.call_raw(address, [fd, level, optname, buffer, len_ptr])
    let err = gowinnet_wsa_last_error()
    let length = gowinffi.read_u32(len_ptr, 0)
    let mutable data = bytes.new()
    if not gowinnet_is_socket_error(result.r1) then {
        let mutable actual = length
        if actual > max_len then { actual = max_len }
        if actual > 0 then { data = gowinnet_read_bytes_safe(buffer, actual) }
    }
    _runtime_mem_free(buffer)
    _runtime_mem_free(len_ptr)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: data)
}

function gowinnet_read_bytes_safe(pointer: integer, length: integer) -> Bytes {
    return gowinffi.read_bytes(pointer, length)
}

function gowinnet_getsockopt_int(fd: integer, level: integer, opt: integer) -> Result<integer, Error> {
    let found = gowinffi.api("ws2_32.dll", "getsockopt")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(4)
    let len_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(buffer, 0, 0)
    gowinffi.write_u32(len_ptr, 0, 4)
    let result = gowinffi.call_raw(address, [fd, level, opt, buffer, len_ptr])
    let err = gowinnet_wsa_last_error()
    let value = gowinffi.read_i32(buffer, 0)
    _runtime_mem_free(buffer)
    _runtime_mem_free(len_ptr)
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: value)
}

function gowinnet_setsockopt_bytes(fd: integer, level: integer, optname: integer, value: Bytes) -> Result<unit, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "setsockopt")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let length = bytes.length(value)
    let mutable buffer = 0
    if length > 0 then {
        buffer = _runtime_mem_alloc(length)
        _runtime_mem_write(buffer, value)
    }
    let result = gowinffi.call_raw(address, [fd, level, optname, buffer, length])
    let err = gowinnet_wsa_last_error()
    if buffer != 0 then { _runtime_mem_free(buffer) }
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: ())
}

function gowinnet_setsockopt(fd: integer, level: integer, optname: integer, value: Bytes) -> Result<unit, Error> {
    return gowinnet_setsockopt_bytes(fd, level, optname, value)
}

function gowinnet_setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Result<unit, Error> {
    let data = bytes.new(4)
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
    return gowinnet_setsockopt_bytes(fd, level, opt, data)
}

function gowinnet_setsockopt_linger(fd: integer, level: integer, opt: integer, linger: Linger) -> Result<unit, Error> {
    let data = bytes.new(4)
    bytes.append(data, linger.onoff & 255)
    bytes.append(data, (linger.onoff >> 8) & 255)
    bytes.append(data, linger.linger & 255)
    bytes.append(data, (linger.linger >> 8) & 255)
    return gowinnet_setsockopt_bytes(fd, level, opt, data)
}

function gowinnet_setsockopt_inet4_addr(fd: integer, level: integer, opt: integer, value: Bytes) -> Result<unit, Error> {
    if bytes.length(value) != 4 then {
        return Result.error(problem: gowinnet_wsa_error(10022))
    }
    return gowinnet_setsockopt_bytes(fd, level, opt, value)
}

function gowinnet_setsockopt_ip_mreq(fd: integer, level: integer, opt: integer, mreq: IPMreq) -> Result<unit, Error> {
    if bytes.length(mreq.multiaddr) != 4 or bytes.length(mreq.interface_field) != 4 then {
        return Result.error(problem: gowinnet_wsa_error(10022))
    }
    let data = bytes.new(8)
    bytes.append_bytes(data, mreq.multiaddr)
    bytes.append_bytes(data, mreq.interface_field)
    return gowinnet_setsockopt_bytes(fd, level, opt, data)
}

function gowinnet_setsockopt_ipv6_mreq(fd: integer, level: integer, opt: integer, mreq: IPv6Mreq) -> Result<unit, Error> {
    if bytes.length(mreq.multiaddr) != 16 then {
        return Result.error(problem: gowinnet_wsa_error(10022))
    }
    let data = bytes.new(20)
    bytes.append_bytes(data, mreq.multiaddr)
    let iface = mreq.interface_field
    bytes.append(data, iface & 255)
    bytes.append(data, (iface >> 8) & 255)
    bytes.append(data, (iface >> 16) & 255)
    bytes.append(data, (iface >> 24) & 255)
    return gowinnet_setsockopt_bytes(fd, level, opt, data)
}

function gowinnet_setsockopt_timeval(fd: integer, level: integer, opt: integer, tv: Timeval) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "SetsockoptTimeval is not supported on Windows",
        code: SYSCALL_EWINDOWS))
}

// ---- WSAIoctl / WSAEnumProtocols ------------------------------------------

function gowinnet_wsa_ioctl(s: integer, iocc: integer, inbuf: Bytes, out_size: integer, overlapped: integer, completion_routine: integer) -> Result<Bytes, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "WSAIoctl")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let in_len = bytes.length(inbuf)
    let mutable in_ptr = 0
    if in_len > 0 then {
        in_ptr = _runtime_mem_alloc(in_len)
        _runtime_mem_write(in_ptr, inbuf)
    }
    let mutable out_ptr = 0
    if out_size > 0 then { out_ptr = _runtime_mem_alloc(out_size) }
    let returned_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(returned_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [s, iocc, in_ptr, in_len, out_ptr, out_size, returned_ptr, overlapped, completion_routine])
    let err = gowinnet_wsa_last_error()
    let returned = gowinffi.read_u32(returned_ptr, 0)
    let mutable data = bytes.new()
    if not gowinnet_is_socket_error(result.r1) then {
        let mutable actual = returned
        if actual > out_size then { actual = out_size }
        if actual > 0 and out_ptr != 0 then { data = gowinffi.read_bytes(out_ptr, actual) }
    }
    _runtime_mem_free(returned_ptr)
    if in_ptr != 0 then { _runtime_mem_free(in_ptr) }
    if out_ptr != 0 then { _runtime_mem_free(out_ptr) }
    if gowinnet_is_socket_error(result.r1) then {
        return Result.error(problem: gowinnet_wsa_error(err))
    }
    return Result.ok(value: data)
}

function gowinnet_enum_protocols_parse(buffer: integer, count: integer) -> [GowinProtocolInfo] {
    let mutable out: [GowinProtocolInfo] = []
    let mutable index = 0
    while index < count {
        let base = buffer + index * 628
        let data4 = gowinffi.read_bytes(base + 28, 8)
        let provider = GUID(
            data1: gowinffi.read_u32(base, 20),
            data2: gowinffi.read_u16(base, 24),
            data3: gowinffi.read_u16(base, 26),
            data4: data4)
        let mutable entries: [integer] = []
        let mutable i = 0
        while i < 7 {
            entries.push(gowinffi.read_u32(base + 44 + i * 4, 0))
            i += 1
        }
        let channel = GowinProtocolChain(
            chainlen: gowinffi.read_i32(base, 40),
            chainentries: entries)
        let name_units = gowinnet_wide_units(base + 116, 256)
        let name = gowinffi.read_utf16(base + 116, name_units)
        out.push(GowinProtocolInfo(
            serviceflags1: gowinffi.read_u32(base, 0),
            serviceflags2: gowinffi.read_u32(base, 4),
            serviceflags3: gowinffi.read_u32(base, 8),
            serviceflags4: gowinffi.read_u32(base, 12),
            providerflags: gowinffi.read_u32(base, 16),
            providerid: provider,
            catalogentryid: gowinffi.read_u32(base, 36),
            protocolchain: channel,
            version: gowinffi.read_i32(base, 72),
            addressfamily: gowinffi.read_i32(base, 76),
            maxsockaddr: gowinffi.read_i32(base, 80),
            minsockaddr: gowinffi.read_i32(base, 84),
            sockettype: gowinffi.read_i32(base, 88),
            protocol: gowinffi.read_i32(base, 92),
            protocolmaxoffset: gowinffi.read_i32(base, 96),
            networkbyteorder: gowinffi.read_i32(base, 100),
            securityscheme: gowinffi.read_i32(base, 104),
            messagesize: gowinffi.read_u32(base, 108),
            providerreserved: gowinffi.read_u32(base, 112),
            protocolname: name))
        index += 1
    }
    return out
}

function gowinnet_wsa_enum_protocols(protocols: [integer]) -> Result<[GowinProtocolInfo], Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "WSAEnumProtocolsW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable proto_ptr = 0
    if protocols.length() > 0 then {
        proto_ptr = _runtime_mem_alloc(protocols.length() * 4)
        let mutable i = 0
        while i < protocols.length() {
            gowinffi.write_u32(proto_ptr, i * 4, protocols[i])
            i += 1
        }
    }
    let len_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(len_ptr, 0, 0)
    let first = gowinffi.call_raw(address, [proto_ptr, 0, len_ptr])
    let first_err = gowinnet_wsa_last_error()
    let mutable needed = gowinffi.read_u32(len_ptr, 0)
    if not gowinnet_is_socket_error(first.r1) then {
        _runtime_mem_free(len_ptr)
        if proto_ptr != 0 then { _runtime_mem_free(proto_ptr) }
        return Result.ok(value: [])
    }
    if first_err != 10055 and first_err != 122 then {
        _runtime_mem_free(len_ptr)
        if proto_ptr != 0 then { _runtime_mem_free(proto_ptr) }
        return Result.error(problem: gowinnet_wsa_error(first_err))
    }
    if needed <= 0 or needed > 16777216 then {
        _runtime_mem_free(len_ptr)
        if proto_ptr != 0 then { _runtime_mem_free(proto_ptr) }
        return Result.error(problem: gowinnet_wsa_error(10055))
    }
    let buffer = _runtime_mem_alloc(needed)
    gowinffi.write_u32(len_ptr, 0, needed)
    let second = gowinffi.call_raw(address, [proto_ptr, buffer, len_ptr])
    let second_err = gowinnet_wsa_last_error()
    let count = second.r1 & 4294967295
    let mutable items: [GowinProtocolInfo] = []
    if not gowinnet_is_socket_error(second.r1) then {
        items = gowinnet_enum_protocols_parse(buffer, count)
    }
    _runtime_mem_free(buffer)
    _runtime_mem_free(len_ptr)
    if proto_ptr != 0 then { _runtime_mem_free(proto_ptr) }
    if gowinnet_is_socket_error(second.r1) then {
        return Result.error(problem: gowinnet_wsa_error(second_err))
    }
    return Result.ok(value: items)
}

// ---- ConnectEx / AcceptEx / TransmitFile -----------------------------------

function gowinnet_connect_ex(fd: integer, sa: Sockaddr, send_buf: integer, send_data_len: integer, bytes_sent: integer, overlapped: integer) -> Result<unit, Error> {
    when gowinffi.load_connect_ex() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let address = gowinffi.connect_ex_address()
    if address == 0 then {
        return Result.error(problem: gowinnet_wsa_error(10047))
    }
    let raw = gowinnet_sockaddr_to_raw(sa)
    let mutable data = bytes.new()
    let mutable length = 0
    when raw is {
        Result.ok(value: pair) => {
            let (encoded, len) = pair
            data = encoded
            length = len
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(length)
    _runtime_mem_write(buffer, data)
    let result = gowinffi.call_raw(address, [fd, buffer, length, send_buf, send_data_len, bytes_sent, overlapped])
    let wsa = gowinnet_wsa_last_error()
    _runtime_mem_free(buffer)
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = wsa
    if code == 0 then { code = result.errno }
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinnet_wsa_error(code))
}

function gowinnet_accept_ex(ls: integer, accepted_socket: integer, buf_ptr: integer, rxdatalen: integer, laddrlen: integer, raddrlen: integer, recvd_ptr: integer, overlapped_ptr: integer) -> Result<unit, Error> {
    let found = gowinffi.api("mswsock.dll", "AcceptEx")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [ls, accepted_socket, buf_ptr, rxdatalen, laddrlen, raddrlen, recvd_ptr, overlapped_ptr])
    let wsa = gowinnet_wsa_last_error()
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = wsa
    if code == 0 then { code = result.errno }
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinnet_wsa_error(code))
}

function gowinnet_get_accept_ex_sockaddrs(buf_ptr: integer, rxdatalen: integer, laddrlen: integer, raddrlen: integer, lrsa_ptr: integer, lrsalen_ptr: integer, rrsa_ptr: integer, rrsalen_ptr: integer) -> Result<unit, Error> {
    let found = gowinffi.api("mswsock.dll", "GetAcceptExSockaddrs")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable result = gowinffi.call_raw(address, [buf_ptr, rxdatalen, laddrlen, raddrlen, lrsa_ptr, lrsalen_ptr, rrsa_ptr, rrsalen_ptr])
    return Result.ok(value: ())
}

function gowinnet_transmit_file(s: integer, file_handle: integer, bytes_to_write: integer, bytes_per_send: integer, overlapped: integer, transmit_buf: integer, flags: integer) -> Result<unit, Error> {
    let found = gowinffi.api("mswsock.dll", "TransmitFile")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [s, file_handle, bytes_to_write, bytes_per_send, overlapped, transmit_buf, flags])
    let wsa = gowinnet_wsa_last_error()
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = wsa
    if code == 0 then { code = result.errno }
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinnet_wsa_error(code))
}

// ---- protocol / service databases -----------------------------------------

function gowinnet_read_string_list(pointer: integer) -> [string] {
    let mutable out: [string] = []
    if pointer == 0 then { return out }
    let mutable i = 0
    while i < 64 {
        let item = gowinffi.read_pointer(pointer, i * 8)
        if item == 0 then { break }
        out.push(gowinffi.read_cstr(item))
        i += 1
    }
    return out
}

function gowinnet_get_proto_by_name(name: string) -> Result<GowinProtoent, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "getprotobyname")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let cname = gowinffi.alloc_cstr(name)
    let result = gowinffi.call_raw(address, [cname])
    let wsa = gowinnet_wsa_last_error()
    let pointer = result.r1
    let mutable entry = GowinProtoent(name: "", aliases: [], proto: 0)
    if pointer != 0 then {
        let name_ptr = gowinffi.read_pointer(pointer, 0)
        let aliases_ptr = gowinffi.read_pointer(pointer, 8)
        let proto = gowinffi.read_u16(pointer, 16)
        let pname = gowinffi.read_cstr(name_ptr)
        let aliases = gowinnet_read_string_list(aliases_ptr)
        entry = GowinProtoent(name: pname, aliases: aliases, proto: proto)
    }
    _runtime_mem_free(cname)
    if pointer == 0 then {
        let mutable code = wsa
        if code == 0 then { code = 11004 }
        return Result.error(problem: gowinnet_wsa_error(code))
    }
    return Result.ok(value: entry)
}

function gowinnet_get_serv_by_name(name: string, proto: string) -> Result<GowinServent, Error> {
    when gowinnet_ensure_started() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let found = gowinffi.api("ws2_32.dll", "getservbyname")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let cname = gowinffi.alloc_cstr(name)
    let cproto = gowinffi.alloc_cstr(proto)
    let result = gowinffi.call_raw(address, [cname, cproto])
    let wsa = gowinnet_wsa_last_error()
    let pointer = result.r1
    let mutable entry = GowinServent(name: "", aliases: [], proto: "", port: 0)
    if pointer != 0 then {
        let name_ptr = gowinffi.read_pointer(pointer, 0)
        let aliases_ptr = gowinffi.read_pointer(pointer, 8)
        let proto_ptr = gowinffi.read_pointer(pointer, 16)
        let raw_port = gowinffi.read_u16(pointer, 24)
        let port = ((raw_port & 255) << 8) | ((raw_port >> 8) & 255)
        let sname = gowinffi.read_cstr(name_ptr)
        let aliases = gowinnet_read_string_list(aliases_ptr)
        let sproto = gowinffi.read_cstr(proto_ptr)
        entry = GowinServent(name: sname, aliases: aliases, proto: sproto, port: port)
    }
    _runtime_mem_free(cname)
    _runtime_mem_free(cproto)
    if pointer == 0 then {
        let mutable code = wsa
        if code == 0 then { code = 11004 }
        return Result.error(problem: gowinnet_wsa_error(code))
    }
    return Result.ok(value: entry)
}

// ---- adapter and interface queries ----------------------------------------

function gowinnet_parse_ip_addr_list(base_pointer: integer) -> [GowinIpAddrString] {
    let mutable out: [GowinIpAddrString] = []
    let mutable current = base_pointer
    let mutable guard = 0
    while current != 0 and guard < 128 {
        let ip = gowinffi.read_cstr(current + 8)
        let mask = gowinffi.read_cstr(current + 24)
        let context = gowinffi.read_u32(current, 40)
        out.push(GowinIpAddrString(ip_address: ip, ip_mask: mask, context: context))
        let next = gowinffi.read_pointer(current, 0)
        if next == current then { break }
        current = next
        guard += 1
    }
    return out
}

function gowinnet_get_adapters_info() -> Result<[GowinIpAdapterInfo], Error> {
    let found = gowinffi.api("iphlpapi.dll", "GetAdaptersInfo")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let size_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(size_ptr, 0, 0)
    let first = gowinffi.call_raw(address, [0, size_ptr])
    let first_rc = first.r1 & 4294967295
    let mutable size = gowinffi.read_u32(size_ptr, 0)
    if first_rc != 0 and first_rc != 111 then {
        _runtime_mem_free(size_ptr)
        return Result.error(problem: gowinffi.win_error_code(first_rc))
    }
    if size == 0 then {
        _runtime_mem_free(size_ptr)
        return Result.ok(value: [])
    }
    let mutable buffer = 0
    let mutable rc = 0
    let mutable attempt = 0
    while attempt < 4 {
        buffer = _runtime_mem_alloc(size)
        gowinffi.write_u32(size_ptr, 0, size)
        let call_result = gowinffi.call_raw(address, [buffer, size_ptr])
        rc = call_result.r1 & 4294967295
        if rc == 0 then { break }
        if rc == 111 then {
            let next_size = gowinffi.read_u32(size_ptr, 0)
            _runtime_mem_free(buffer)
            buffer = 0
            if next_size <= size then { break }
            size = next_size
        } else {
            break
        }
        attempt += 1
    }
    _runtime_mem_free(size_ptr)
    if rc != 0 then {
        if buffer != 0 then { _runtime_mem_free(buffer) }
        return Result.error(problem: gowinffi.win_error_code(rc))
    }
    let mutable out: [GowinIpAdapterInfo] = []
    let mutable current = buffer
    let mutable guard = 0
    while current != 0 and guard < 128 {
        let comboindex = gowinffi.read_u32(current, 8)
        let adaptername = gowinffi.read_cstr_fixed(current + 12, 260)
        let description = gowinffi.read_cstr_fixed(current + 272, 132)
        let addresslength = gowinffi.read_u32(current, 404)
        let mutable addr_len = addresslength
        if addr_len > 8 then { addr_len = 8 }
        let address = gowinffi.read_bytes(current + 408, addr_len)
        let index = gowinffi.read_u32(current, 416)
        let type_field = gowinffi.read_u32(current, 420)
        let dhcp_raw = gowinffi.read_u32(current, 424)
        let mutable dhcpenabled = false
        if dhcp_raw != 0 then { dhcpenabled = true }
        let current_ip_ptr = gowinffi.read_pointer(current, 432)
        let mutable current_ip = ""
        if current_ip_ptr != 0 then {
            current_ip = gowinffi.read_cstr(current_ip_ptr + 8)
        }
        let ip_addresses = gowinnet_parse_ip_addr_list(current + 440)
        let gateway_list = gowinnet_parse_ip_addr_list(current + 488)
        let dhcp_server = gowinnet_parse_ip_addr_list(current + 536)
        let wins_raw = gowinffi.read_u32(current, 584)
        let mutable have_wins = false
        if wins_raw != 0 then { have_wins = true }
        let primary_wins = gowinnet_parse_ip_addr_list(current + 592)
        let secondary_wins = gowinnet_parse_ip_addr_list(current + 640)
        let lease_obtained = gowinffi.read_u64(current, 688)
        let lease_expires = gowinffi.read_u64(current, 696)
        out.push(GowinIpAdapterInfo(
            comboindex: comboindex,
            adaptername: adaptername,
            description: description,
            addresslength: addresslength,
            address: address,
            index: index,
            type_field: type_field,
            dhcpenabled: dhcpenabled,
            current_ip: current_ip,
            ip_addresses: ip_addresses,
            gateway_list: gateway_list,
            dhcp_server: dhcp_server,
            have_wins: have_wins,
            primary_wins: primary_wins,
            secondary_wins: secondary_wins,
            lease_obtained: lease_obtained,
            lease_expires: lease_expires))
        let next = gowinffi.read_pointer(current, 0)
        if next == current then { break }
        current = next
        guard += 1
    }
    if buffer != 0 then { _runtime_mem_free(buffer) }
    return Result.ok(value: out)
}

function gowinnet_get_if_entry(index: integer) -> Result<GowinMibIfRow, Error> {
    let found = gowinffi.api("iphlpapi.dll", "GetIfEntry")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(860)
    gowinffi.write_u32(buffer, 512, index)
    let result = gowinffi.call_raw(address, [buffer])
    let rc = result.r1 & 4294967295
    if rc != 0 then {
        _runtime_mem_free(buffer)
        return Result.error(problem: gowinffi.win_error_code(rc))
    }
    let units = gowinnet_wide_units(buffer, 256)
    let name = gowinffi.read_utf16(buffer, units)
    let if_index = gowinffi.read_u32(buffer, 512)
    let type_field = gowinffi.read_u32(buffer, 516)
    let mtu = gowinffi.read_u32(buffer, 520)
    let speed = gowinffi.read_u32(buffer, 524)
    let physaddrlen = gowinffi.read_u32(buffer, 528)
    let mutable phys_len = physaddrlen
    if phys_len > 8 then { phys_len = 8 }
    let physaddr = gowinffi.read_bytes(buffer + 532, phys_len)
    let adminstatus = gowinffi.read_u32(buffer, 540)
    let operstatus = gowinffi.read_u32(buffer, 544)
    let lastchange = gowinffi.read_u32(buffer, 548)
    let inoctets = gowinffi.read_u32(buffer, 552)
    let inucastpkts = gowinffi.read_u32(buffer, 556)
    let innucastpkts = gowinffi.read_u32(buffer, 560)
    let indiscards = gowinffi.read_u32(buffer, 564)
    let inerrors = gowinffi.read_u32(buffer, 568)
    let inunknownprotos = gowinffi.read_u32(buffer, 572)
    let outoctets = gowinffi.read_u32(buffer, 576)
    let outucastpkts = gowinffi.read_u32(buffer, 580)
    let outnucastpkts = gowinffi.read_u32(buffer, 584)
    let outdiscards = gowinffi.read_u32(buffer, 588)
    let outerrors = gowinffi.read_u32(buffer, 592)
    let outqlen = gowinffi.read_u32(buffer, 596)
    let descrlen = gowinffi.read_u32(buffer, 600)
    let mutable descr_max = descrlen
    if descr_max > 256 then { descr_max = 256 }
    let descr = gowinffi.read_cstr_fixed(buffer + 604, descr_max)
    _runtime_mem_free(buffer)
    return Result.ok(value: GowinMibIfRow(
        name: name,
        index: if_index,
        type_field: type_field,
        mtu: mtu,
        speed: speed,
        physaddrlen: physaddrlen,
        physaddr: physaddr,
        adminstatus: adminstatus,
        operstatus: operstatus,
        lastchange: lastchange,
        inoctets: inoctets,
        inucastpkts: inucastpkts,
        innucastpkts: innucastpkts,
        indiscards: indiscards,
        inerrors: inerrors,
        inunknownprotos: inunknownprotos,
        outoctets: outoctets,
        outucastpkts: outucastpkts,
        outnucastpkts: outnucastpkts,
        outdiscards: outdiscards,
        outerrors: outerrors,
        outqlen: outqlen,
        descrlen: descrlen,
        descr: descr))
}

// ---- RawConn / Conn constructors ------------------------------------------

function gowinnet_new_raw_conn(handle: integer, network: string) -> RawConn {
    return RawConn(handle: handle, network: network)
}

function gowinnet_new_conn(handle: integer, network: string) -> Conn {
    return Conn(raw: RawConn(handle: handle, network: network))
}
