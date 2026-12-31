// X standard library: low-level socket helpers shared by the final net modules
// (module netsock)
//
// Wraps the raw socket runtime primitives with raw (status, payload) results
// mapped onto X Result values, plus small platform-neutral helpers for
// sockaddr parsing, shutdown, timeouts, linger, keep-alive tuning and
// interface MTU lookup.  FFI is used only for operations the runtime does not
// expose directly (getsockname, getpeername, shutdown and MTU queries).

module netsock

import bytes
import errors
import os
import strings
import winffi

record NetsockSockAddr {
    family_code: integer,
    host: string,
    port: integer,
    path: string,
}

function netsock_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function netsock_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netsock_unsupported(message: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: message)
}

// ------------------------------------------------------------------ bytes

function netsock_le16(value: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    return out
}

function netsock_le32(value: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
    return out
}

function netsock_le64(value: integer) -> Bytes {
    let out = bytes.new()
    let mutable shift = 0
    while shift < 64 {
        bytes.append(out, (value >> shift) & 255)
        shift += 8
    }
    return out
}

function netsock_byte(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    when bytes.get(data, offset) is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
}

function netsock_u16(data: Bytes, offset: integer) -> integer {
    return netsock_byte(data, offset) | (netsock_byte(data, offset + 1) << 8)
}

function netsock_u32(data: Bytes, offset: integer) -> integer {
    let mutable out = netsock_byte(data, offset)
    out = out | (netsock_byte(data, offset + 1) << 8)
    out = out | (netsock_byte(data, offset + 2) << 16)
    out = out | (netsock_byte(data, offset + 3) << 24)
    return out
}

function netsock_be16(data: Bytes, offset: integer) -> integer {
    return (netsock_byte(data, offset) << 8) | netsock_byte(data, offset + 1)
}

function netsock_hex16(value: integer) -> string {
    let mutable sb = new_string_builder()
    let digits = "0123456789abcdef"
    let mutable started = false
    let mutable shift = 12
    while shift >= 0 {
        let nibble = (value >> shift) & 15
        if nibble != 0 or started or shift == 0 then {
            started = true
            sb.append_char(digits[nibble])
        }
        shift -= 4
    }
    return sb.to_string()
}

function netsock_format_ipv4(data: Bytes, offset: integer) -> string {
    let mutable result = string(netsock_byte(data, offset))
    result = result + "." + string(netsock_byte(data, offset + 1))
    result = result + "." + string(netsock_byte(data, offset + 2))
    result = result + "." + string(netsock_byte(data, offset + 3))
    return result
}

function netsock_format_ipv6(data: Bytes, offset: integer) -> string {
    let mutable groups: [integer] = []
    let mutable i = 0
    while i < 8 {
        let hi = netsock_byte(data, offset + i * 2)
        let lo = netsock_byte(data, offset + i * 2 + 1)
        groups.push((hi << 8) | lo)
        i += 1
    }
    let mutable best_start = -1
    let mutable best_len = 0
    let mutable run_start = -1
    let mutable run_len = 0
    i = 0
    while i < 8 {
        if groups[i] == 0 then {
            if run_start < 0 then {
                run_start = i
                run_len = 0
            }
            run_len += 1
            if run_len > best_len then {
                best_start = run_start
                best_len = run_len
            }
        } else {
            run_start = -1
            run_len = 0
        }
        i += 1
    }
    if best_len < 2 then {
        best_start = -1
        best_len = 0
    }
    let mutable result = ""
    i = 0
    while i < 8 {
        if best_start >= 0 and i == best_start then {
            result = result + "::"
            i += best_len
        } else {
            if result.length() > 0 and not strings.ends_with(result, ":") then {
                result = result + ":"
            }
            result = result + netsock_hex16(groups[i])
            i += 1
        }
    }
    return result
}

// ------------------------------------------------------------------ FFI

function netsock_library_name() -> string {
    if os.is_windows() then { return "ws2_32.dll" }
    return ""
}

function netsock_symbol_in(library_name: string, symbol: string) -> Result<integer, Error> {
    let loaded = winffi.load(library_name)
    when loaded is {
        Result.ok(value: handle) => {
            let found = winffi.lookup(handle, symbol)
            when found is {
                Result.ok(value: address) => { return Result.ok(value: address) }
                Result.error(problem: e) => {
                    let _ = winffi.close(handle)
                    return Result.error(problem: e)
                }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: netsock_error("netsock: symbol lookup failed"))
}

function netsock_symbol(symbol: string) -> Result<integer, Error> {
    return netsock_symbol_in(netsock_library_name(), symbol)
}

function netsock_ffi_alloc(size: integer) -> Result<integer, Error> {
    if size < 0 then {
        return Result.error(problem: netsock_invalid("ffi.alloc: invalid size"))
    }
    return Result.ok(value: winffi.mem_alloc(size))
}

function netsock_ffi_read(pointer: integer, length: integer) -> Result<Bytes, Error> {
    if pointer == 0 and length > 0 then {
        return Result.error(problem: netsock_invalid("ffi.read: null pointer"))
    }
    if length < 0 then {
        return Result.error(problem: netsock_invalid("ffi.read: invalid length"))
    }
    return Result.ok(value: winffi.mem_read(pointer, length))
}

function netsock_ffi_write(pointer: integer, data: Bytes) -> Result<unit, Error> {
    if pointer == 0 and bytes.length(data) > 0 then {
        return Result.error(problem: netsock_invalid("ffi.write: null pointer"))
    }
    let _written = winffi.mem_write(pointer, data)
    return Result.ok(value: ())
}

function netsock_ffi_free(pointer: integer) {
    if pointer != 0 then {
        winffi.mem_free(pointer)
    }
}

// ------------------------------------------------------------------ sockaddr

function netsock_sockaddr_from_bytes(data: Bytes, length: integer) -> NetsockSockAddr {
    let mutable family_code = 0
    if os.is_windows() or os.is_linux() then {
        family_code = netsock_u16(data, 0)
    } else {
        family_code = netsock_byte(data, 1)
    }
    let port = netsock_be16(data, 2)
    if family_code == 1 then {
        // Unix domain sockaddr: family followed by the path bytes.
        let mutable limit = length
        if limit > bytes.length(data) then { limit = bytes.length(data) }
        if limit < 2 then { limit = 2 }
        let mutable start = 2
        let mutable prefix = ""
        if start < limit and netsock_byte(data, start) == 0 and limit > start + 1 then {
            prefix = "@"
            start += 1
        }
        let mutable end = start
        while end < limit and netsock_byte(data, end) != 0 {
            end += 1
        }
        let mutable path = prefix
        if end > start then {
            let piece = bytes.slice(data, start, end)
            when bytes.to_string(piece) is {
                Result.ok(value: text) => { path = prefix + text }
                Result.error(problem: _) => {}
            }
        }
        return NetsockSockAddr(family_code: family_code, host: "", port: 0, path: path)
    }
    if family_code == 2 then {
        return NetsockSockAddr(
            family_code: family_code,
            host: netsock_format_ipv4(data, 4),
            port: port,
            path: "")
    }
    if family_code == 10 or family_code == 23 or family_code == 30 or family_code == 28 then {
        return NetsockSockAddr(
            family_code: family_code,
            host: netsock_format_ipv6(data, 8),
            port: port,
            path: "")
    }
    return NetsockSockAddr(family_code: family_code, host: "", port: port, path: "")
}

function netsock_is_ipv4_text(text: string) -> boolean {
    if text.length() == 0 then { return false }
    let mutable segments = 0
    let mutable digits = 0
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 46 then {
            if digits == 0 or value > 255 then { return false }
            segments += 1
            if segments > 3 then { return false }
            digits = 0
            value = 0
        } else if code >= 48 and code <= 57 then {
            if digits == 0 and code == 48 and i + 1 < text.length() then {
                let next = text[i + 1] as integer
                if next != 46 then { return false }
            }
            digits += 1
            if digits > 3 then { return false }
            value = value * 10 + (code - 48)
        } else {
            return false
        }
        i += 1
    }
    if segments != 3 or digits == 0 or value > 255 then { return false }
    return true
}

function netsock_socket_getsockname_raw(fd: integer) -> Result<(string, integer), Error> {
    let (status, payload) = _runtime_socket_getsockname(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (host, port) = payload as (string, integer)
    return Result.ok(value: (host, port))
}

function netsock_socket_getpeername_raw(fd: integer) -> Result<(string, integer), Error> {
    let (status, payload) = _runtime_socket_getpeername(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (host, port) = payload as (string, integer)
    return Result.ok(value: (host, port))
}

function netsock_socket_address_raw(fd: integer, peer: boolean) -> Result<(string, integer), Error> {
    if peer then {
        return netsock_socket_getpeername_raw(fd)
    }
    return netsock_socket_getsockname_raw(fd)
}

function netsock_socket_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, string, integer), Error> {
    let (status, payload) = _runtime_socket_recvfrom(fd, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (data, host, port) = payload as (Bytes, string, integer)
    return Result.ok(value: (data, host, port))
}

function netsock_socket_get_option(fd: integer, level: integer, option: integer, max_length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_socket_get_option(fd, level, option, max_length)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netsock_socket_pair(kind: string) -> Result<[integer], Error> {
    let (status, payload) = _runtime_socket_pair(kind)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netsock_socket_dup(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_dup(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netsock_get_addr(fd: integer, peer: boolean) -> Result<NetsockSockAddr, Error> {
    let mutable host = ""
    let mutable port = 0
    let consulted = netsock_socket_address_raw(fd, peer)
    when consulted is {
        Result.ok(value: pair) => {
            let (h, p) = pair
            host = h
            port = p
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable family_code = 0
    let mutable path = ""
    let drive_path = host.length() >= 3 and (host[1] as integer) == 58 and ((host[2] as integer) == 92 or (host[2] as integer) == 47)
    if host.length() == 0 then {
        family_code = 1
        path = ""
    } else if strings.starts_with(host, "/") or strings.starts_with(host, "@") or strings.contains(host, "\\") or drive_path then {
        family_code = 1
        path = host
    } else if strings.contains(host, ":") then {
        family_code = 10
    } else if netsock_is_ipv4_text(host) then {
        family_code = 2
    } else {
        family_code = 1
        path = host
    }
    return Result.ok(value: NetsockSockAddr(family_code: family_code, host: host, port: port, path: path))
}

// ------------------------------------------------------------------ options

function netsock_set_option_int(fd: integer, level: string, option: string, value: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_set_option_int(fd, level, option, value)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netsock_get_option_int(fd: integer, level: string, option: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_get_option_int(fd, level, option)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netsock_set_option_bytes(fd: integer, level: integer, option: integer, data: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_set_option(fd, level, option, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netsock_set_nodelay(fd: integer, enabled: boolean) -> Result<unit, Error> {
    let mutable value = 0
    if enabled then { value = 1 }
    return netsock_set_option_int(fd, "tcp", "nodelay", value)
}

function netsock_set_keepalive(fd: integer, enabled: boolean) -> Result<unit, Error> {
    let mutable value = 0
    if enabled then { value = 1 }
    return netsock_set_option_int(fd, "socket", "keepalive", value)
}

function netsock_set_reuseaddr(fd: integer, enabled: boolean) -> Result<unit, Error> {
    let mutable value = 0
    if enabled then { value = 1 }
    return netsock_set_option_int(fd, "socket", "reuseaddr", value)
}

function netsock_set_read_buffer(fd: integer, size: integer) -> Result<unit, Error> {
    if size <= 0 then {
        return Result.error(problem: netsock_invalid("netsock: invalid read buffer size"))
    }
    return netsock_set_option_int(fd, "socket", "rcvbuf", size)
}

function netsock_set_write_buffer(fd: integer, size: integer) -> Result<unit, Error> {
    if size <= 0 then {
        return Result.error(problem: netsock_invalid("netsock: invalid write buffer size"))
    }
    return netsock_set_option_int(fd, "socket", "sndbuf", size)
}

function netsock_set_timeout(fd: integer, read_direction: boolean, timeout_ms: integer) -> Result<unit, Error> {
    let mutable ms = timeout_ms
    if ms < 0 then { ms = 0 }
    if os.is_windows() then {
        let mutable option = 0x1005
        if read_direction then { option = 0x1006 }
        return netsock_set_option_bytes(fd, 65535, option, netsock_le32(ms))
    }
    if os.is_linux() then {
        let mutable option = 21
        if read_direction then { option = 20 }
        let seconds = ms / 1000
        let micros = (ms % 1000) * 1000
        let payload = bytes.new()
        bytes.append_bytes(payload, netsock_le64(seconds))
        bytes.append_bytes(payload, netsock_le64(micros))
        return netsock_set_option_bytes(fd, 1, option, payload)
    }
    // macOS and the BSDs use a 16-byte timeval (64-bit seconds + 32-bit usec + pad).
    let mutable option = 0x1005
    if read_direction then { option = 0x1006 }
    let seconds = ms / 1000
    let micros = (ms % 1000) * 1000
    let payload = bytes.new()
    bytes.append_bytes(payload, netsock_le64(seconds))
    bytes.append_bytes(payload, netsock_le32(micros))
    bytes.append_bytes(payload, netsock_le32(0))
    return netsock_set_option_bytes(fd, 65535, option, payload)
}

function netsock_set_linger(fd: integer, seconds: integer) -> Result<unit, Error> {
    let mutable level = 65535
    if os.is_linux() then { level = 1 }
    let payload = bytes.new()
    if os.is_windows() then {
        let mutable onoff = 0
        let mutable value = 0
        if seconds >= 0 then {
            onoff = 1
            value = seconds
            if value > 65535 then { value = 65535 }
        }
        bytes.append_bytes(payload, netsock_le16(onoff))
        bytes.append_bytes(payload, netsock_le16(value))
    } else {
        let mutable onoff = 0
        let mutable value = 0
        if seconds >= 0 then {
            onoff = 1
            value = seconds
        }
        bytes.append_bytes(payload, netsock_le32(onoff))
        bytes.append_bytes(payload, netsock_le32(value))
    }
    return netsock_set_option_bytes(fd, level, 128, payload)
}

function netsock_set_tcp_option_seconds(fd: integer, option: integer, seconds: integer) -> Result<unit, Error> {
    if seconds <= 0 then { return Result.ok(value: ()) }
    return netsock_set_option_bytes(fd, 6, option, netsock_le32(seconds))
}

function netsock_set_tcp_option_count(fd: integer, option: integer, count: integer) -> Result<unit, Error> {
    if count <= 0 then { return Result.ok(value: ()) }
    return netsock_set_option_bytes(fd, 6, option, netsock_le32(count))
}

function netsock_keepalive_idle_option() -> integer {
    if os.is_windows() then { return 3 }
    if os.is_macos() then { return 0x10 }
    return 4
}

function netsock_keepalive_interval_option() -> integer {
    if os.is_windows() then { return 17 }
    if os.is_macos() then { return 0x101 }
    return 5
}

function netsock_keepalive_count_option() -> integer {
    if os.is_windows() then { return 16 }
    if os.is_macos() then { return 0x102 }
    return 6
}

// ------------------------------------------------------------------ shutdown

function netsock_shutdown(fd: integer, how: integer) -> Result<unit, Error> {
    let symbol_result = netsock_symbol("shutdown")
    let mutable symbol = 0
    when symbol_result is {
        Result.ok(value: address) => { symbol = address }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let rc = winffi.call2(symbol, fd, how)
    if rc != 0 then {
        return Result.error(problem: netsock_error("netsock: shutdown failed"))
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------------ MTU

function netsock_interface_mtu(name: string, index: integer) -> integer {
    if os.is_windows() then {
        let library_result = netsock_symbol_in("iphlpapi.dll", "GetIfEntry")
        let mutable get_if_entry = 0
        when library_result is {
            Result.ok(value: address) => { get_if_entry = address }
            Result.error(problem: _) => { return 0 }
        }
        let mutable buffer = 0
        when netsock_ffi_alloc(1024) is {
            Result.ok(value: pointer) => { buffer = pointer }
            Result.error(problem: _) => { return 0 }
        }
        let write_result = netsock_ffi_write(buffer + 512, netsock_le32(index))
        when write_result is {
            Result.error(problem: _) => {
                netsock_ffi_free(buffer)
                return 0
            }
            Result.ok(value: _) => {}
        }
        let rc = winffi.call1(get_if_entry, buffer)
        let mutable mtu = 0
        if rc == 0 then {
            when netsock_ffi_read(buffer + 520, 4) is {
                Result.ok(value: raw) => { mtu = netsock_u32(raw, 0) }
                Result.error(problem: _) => { mtu = 0 }
            }
        }
        netsock_ffi_free(buffer)
        return mtu
    }
    // POSIX: socket(AF_INET, SOCK_DGRAM, 0) + ioctl(SIOCGIFMTU).
    let mutable socket_symbol = 0
    when netsock_symbol("socket") is {
        Result.ok(value: address) => { socket_symbol = address }
        Result.error(problem: _) => { return 0 }
    }
    let mutable ioctl_symbol = 0
    when netsock_symbol("ioctl") is {
        Result.ok(value: address) => { ioctl_symbol = address }
        Result.error(problem: _) => { return 0 }
    }
    let mutable close_symbol = 0
    when netsock_symbol("close") is {
        Result.ok(value: address) => { close_symbol = address }
        Result.error(problem: _) => { return 0 }
    }
    let fd = winffi.call3(socket_symbol, 2, 2, 0)
    if fd < 0 or fd > 2147483647 then { return 0 }
    let mutable buffer = 0
    when netsock_ffi_alloc(64) is {
        Result.ok(value: pointer) => { buffer = pointer }
        Result.error(problem: _) => {
            let ignored = winffi.call1(close_symbol, fd)
            return 0
        }
    }
    let write_result = netsock_ffi_write(buffer, bytes.from_string(name))
    when write_result is {
        Result.error(problem: _) => {
            netsock_ffi_free(buffer)
            let ignored = winffi.call1(close_symbol, fd)
            return 0
        }
        Result.ok(value: _) => {}
    }
    let mutable request = 0x8921
    if os.is_macos() then { request = 0xc0206933 }
    let rc = winffi.call3(ioctl_symbol, fd, request, buffer)
    let mutable mtu = 0
    if rc == 0 then {
        when netsock_ffi_read(buffer + 16, 4) is {
            Result.ok(value: raw) => { mtu = netsock_u32(raw, 0) }
            Result.error(problem: _) => { mtu = 0 }
        }
    }
    netsock_ffi_free(buffer)
    let ignored_close = winffi.call1(close_symbol, fd)
    return mtu
}
