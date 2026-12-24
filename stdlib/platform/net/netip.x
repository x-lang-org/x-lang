// X standard library: Go-style IP address values (module netip)
//
// Implements the net/netip value API (Addr, AddrPort, Prefix) including
// IPv4/IPv6 parsing and formatting (RFC 5952 compression), zones, comparisons,
// raw-byte/16-byte/4-byte forms, arithmetic (Next/Prev), masking and prefix
// containment, and text/binary marshaling matching Go's net/netip formats.

module netip

import bytes
import errors
import network
import strings

record NetipAddrRaw {
    valid: boolean,
    is6: boolean,
    octets: Bytes,
    zone: string,
}

record NetipPrefix {
    addr: IpAddress,
    bits: integer,
    valid: boolean,
}

function netip_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netip_zeros(count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function netip_invalid_raw() -> NetipAddrRaw {
    let mutable empty = bytes.new()
    return NetipAddrRaw(valid: false, is6: false, octets: empty, zone: "")
}

function netip_hex_digit(ch: character) -> integer {
    let c = ch as integer
    if c >= 48 and c <= 57 then { return c - 48 }
    if c >= 97 and c <= 102 then { return c - 97 + 10 }
    if c >= 65 and c <= 70 then { return c - 65 + 10 }
    return -1
}

function netip_parse_v4(text: string) -> Bytes {
    let parts = strings.split(text, ".")
    if parts.length() != 4 then { return bytes.new() }
    let out = bytes.new()
    let mutable i = 0
    while i < 4 {
        let part = parts[i]
        let n = part.length()
        if n == 0 or n > 3 then { return bytes.new() }
        if n > 1 and part[0] == '0' then { return bytes.new() }
        let mutable value = 0
        let mutable k = 0
        while k < n {
            let d = (part[k] as integer) - 48
            if d < 0 or d > 9 then { return bytes.new() }
            value = value * 10 + d
            k += 1
        }
        if value > 255 then { return bytes.new() }
        bytes.append(out, value)
        i += 1
    }
    return out
}

function netip_hex_group(value: integer) -> string {
    let digits = "0123456789abcdef"
    let d3 = (value >> 12) & 15
    let d2 = (value >> 8) & 15
    let d1 = (value >> 4) & 15
    let d0 = value & 15
    let mutable sb = new_string_builder()
    let mutable started = false
    if d3 != 0 then { sb.append_char(digits[d3]); started = true }
    if d2 != 0 or started then { sb.append_char(digits[d2]); started = true }
    if d1 != 0 or started then { sb.append_char(digits[d1]); started = true }
    sb.append_char(digits[d0])
    return sb.to_string()
}

function netip_parse_v6_side(part: string) -> Result<[integer], Error> {
    let mutable out: [integer] = []
    if part.length() == 0 then { return Result.ok(value: out) }
    let parts = strings.split(part, ":")
    let mutable i = 0
    while i < parts.length() {
        let token = parts[i]
        if token.length() == 0 or token.length() > 4 then {
            return Result.error(problem: netip_error("invalid IPv6 address"))
        }
        let mutable value = 0
        let mutable k = 0
        while k < token.length() {
            let d = netip_hex_digit(token[k])
            if d < 0 then { return Result.error(problem: netip_error("invalid IPv6 address")) }
            value = value * 16 + d
            k += 1
        }
        out.push(value)
        i += 1
    }
    return Result.ok(value: out)
}

function netip_groups_to_bytes(groups: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < groups.length() {
        bytes.append(out, (groups[i] >> 8) & 255)
        bytes.append(out, groups[i] & 255)
        i += 1
    }
    return out
}

function netip_parse_v6_body(text: string) -> Bytes {
    let mutable text = text
    if strings.contains(text, ".") then {
        let last_colon = strings.last_index(text, ":")
        let mutable colon_pos = -1
        when last_colon is {
            Option.some(value: p) => { colon_pos = p }
            Option.none => { return bytes.new() }
        }
        let tail = text[from colon_pos + 1 until text.length()]
        let v4 = netip_parse_v4(tail)
        if bytes.length(v4) != 4 then { return bytes.new() }
        let high = ((_runtime_bytes_get(v4, 0) & 255) << 8) | (_runtime_bytes_get(v4, 1) & 255)
        let low = ((_runtime_bytes_get(v4, 2) & 255) << 8) | (_runtime_bytes_get(v4, 3) & 255)
        text = text[from 0 until colon_pos + 1] + netip_hex_group(high) + ":" + netip_hex_group(low)
    }
    let dc = strings.find(text, "::")
    when dc is {
        Option.some(value: pos) => {
            let rest = text[from pos + 2 until text.length()]
            let dc2 = strings.find(rest, "::")
            when dc2 is {
                Option.some(value: _) => { return bytes.new() }
                Option.none => { }
            }
            let left_text = text[from 0 until pos]
            let right_text = rest
            let left_result = netip_parse_v6_side(left_text)
            let right_result = netip_parse_v6_side(right_text)
            let mutable left: [integer] = []
            let mutable right: [integer] = []
            when left_result is {
                Result.error(problem: e) => { return bytes.new() }
                Result.ok(value: list) => { left = list }
            }
            when right_result is {
                Result.error(problem: e) => { return bytes.new() }
                Result.ok(value: list) => { right = list }
            }
            let total = left.length() + right.length()
            if total >= 8 then { return bytes.new() }
            let mutable groups = netip_new_groups()
            let mutable i = 0
            while i < left.length() {
                groups[i] = left[i]
                i += 1
            }
            let mutable j = 0
            while j < right.length() {
                groups[8 - right.length() + j] = right[j]
                j += 1
            }
            return netip_groups_to_bytes(groups)
        }
        Option.none => {
            let parts = strings.split(text, ":")
            if parts.length() != 8 then { return bytes.new() }
            let mutable groups = netip_new_groups()
            let mutable i = 0
            while i < 8 {
                let token = parts[i]
                if token.length() == 0 or token.length() > 4 then { return bytes.new() }
                let mutable value = 0
                let mutable k = 0
                while k < token.length() {
                    let d = netip_hex_digit(token[k])
                    if d < 0 then { return bytes.new() }
                    value = value * 16 + d
                    k += 1
                }
                groups[i] = value
                i += 1
            }
            return netip_groups_to_bytes(groups)
        }
    }
    return bytes.new()
}

function netip_new_groups() -> [integer] {
    let mutable groups: [integer] = []
    let mutable i = 0
    while i < 8 {
        groups.push(0)
        i += 1
    }
    return groups
}

function netip_parse_text(text: string) -> NetipAddrRaw {
    if text.length() == 0 then { return netip_invalid_raw() }
    let mutable base = text
    let mutable zone = ""
    let percent = strings.find(text, "%")
    when percent is {
        Option.some(value: pos) => {
            base = text[from 0 until pos]
            zone = text[from pos + 1 until text.length()]
            if zone.length() == 0 then { return netip_invalid_raw() }
        }
        Option.none => { }
    }
    if base.length() == 0 then { return netip_invalid_raw() }
    if strings.contains(base, ":") then {
        let octets = netip_parse_v6_body(base)
        if bytes.length(octets) != 16 then { return netip_invalid_raw() }
        return NetipAddrRaw(valid: true, is6: true, octets: octets, zone: zone)
    }
    if zone.length() > 0 then { return netip_invalid_raw() }
    let octets = netip_parse_v4(base)
    if bytes.length(octets) != 4 then { return netip_invalid_raw() }
    return NetipAddrRaw(valid: true, is6: false, octets: octets, zone: "")
}

function netip_decode(ip: IpAddress) -> NetipAddrRaw {
    return netip_parse_text(ip.text)
}

function netip_is_v4_in6_raw(raw: NetipAddrRaw) -> boolean {
    if not raw.valid or not raw.is6 then { return false }
    let mutable i = 0
    while i < 10 {
        if (_runtime_bytes_get(raw.octets, i) & 255) != 0 then { return false }
        i += 1
    }
    return (_runtime_bytes_get(raw.octets, 10) & 255) == 255 and (_runtime_bytes_get(raw.octets, 11) & 255) == 255
}

function netip_format_v4(octets: Bytes) -> string {
    return string(_runtime_bytes_get(octets, 0) & 255) + "." + string(_runtime_bytes_get(octets, 1) & 255) + "." + string(_runtime_bytes_get(octets, 2) & 255) + "." + string(_runtime_bytes_get(octets, 3) & 255)
}

function netip_format_v6_plain(octets: Bytes) -> string {
    let mutable groups = netip_new_groups()
    let mutable i = 0
    while i < 8 {
        groups[i] = ((_runtime_bytes_get(octets, i * 2) & 255) << 8) | (_runtime_bytes_get(octets, i * 2 + 1) & 255)
        i += 1
    }
    let mutable best_start = -1
    let mutable best_len = 0
    let mutable j = 0
    while j < 8 {
        if groups[j] == 0 then {
            let mutable k = j
            while k < 8 and groups[k] == 0 { k += 1 }
            if k - j > best_len then {
                best_len = k - j
                best_start = j
            }
            j = k
        } else {
            j += 1
        }
    }
    let mutable sb = new_string_builder()
    let mutable idx = 0
    while idx < 8 {
        if best_len >= 2 and idx == best_start then {
            sb.append("::")
            idx = idx + best_len
        } else {
            if idx > 0 and not (best_len >= 2 and idx == best_start + best_len) then {
                sb.append(":")
            }
            sb.append(netip_hex_group(groups[idx]))
            idx += 1
        }
    }
    return sb.to_string()
}

function netip_format_raw(raw: NetipAddrRaw) -> string {
    if not raw.valid then { return "invalid IP" }
    let mutable text = ""
    if raw.is6 then {
        if netip_is_v4_in6_raw(raw) then {
            let mutable tail = bytes.new()
            let mutable i = 12
            while i < 16 {
                bytes.append(tail, _runtime_bytes_get(raw.octets, i) & 255)
                i += 1
            }
            text = "::ffff:" + netip_format_v4(tail)
        } else {
            text = netip_format_v6_plain(raw.octets)
        }
        if raw.zone.length() > 0 then {
            text = text + "%" + raw.zone
        }
    } else {
        text = netip_format_v4(raw.octets)
    }
    return text
}

function netip_to_ip(raw: NetipAddrRaw) -> IpAddress {
    if not raw.valid then {
        return IpAddress(text: "", family: IpFamily.ipv4)
    }
    if raw.is6 then {
        return IpAddress(text: netip_format_raw(raw), family: IpFamily.ipv6)
    }
    return IpAddress(text: netip_format_raw(raw), family: IpFamily.ipv4)
}

function netip_raw_bit_length(raw: NetipAddrRaw) -> integer {
    if not raw.valid then { return 0 }
    if raw.is6 then { return 128 }
    return 32
}

function netip_addr_raw_is_loopback(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if not raw.is6 then {
        return (_runtime_bytes_get(raw.octets, 0) & 255) == 127
    }
    let mutable zero_prefix = true
    let mutable i = 0
    while i < 15 {
        if (_runtime_bytes_get(raw.octets, i) & 255) != 0 then { zero_prefix = false }
        i += 1
    }
    return zero_prefix and (_runtime_bytes_get(raw.octets, 15) & 255) == 1
}

function netip_addr_raw_is_unspecified(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if raw.zone.length() > 0 then { return false }
    let count = bytes.length(raw.octets)
    let mutable i = 0
    while i < count {
        if (_runtime_bytes_get(raw.octets, i) & 255) != 0 then { return false }
        i += 1
    }
    return true
}

function netip_addr_raw_is_multicast(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if not raw.is6 then {
        let first = _runtime_bytes_get(raw.octets, 0) & 255
        return first >= 224 and first <= 239
    }
    return (_runtime_bytes_get(raw.octets, 0) & 255) == 255
}

function netip_addr_raw_is_link_local_unicast(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if not raw.is6 then {
        return (_runtime_bytes_get(raw.octets, 0) & 255) == 169 and (_runtime_bytes_get(raw.octets, 1) & 255) == 254
    }
    let first = _runtime_bytes_get(raw.octets, 0) & 255
    let second = _runtime_bytes_get(raw.octets, 1) & 255
    return first == 254 and (second & 192) == 128
}

function netip_addr_raw_is_link_local_multicast(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if not raw.is6 then {
        return (_runtime_bytes_get(raw.octets, 0) & 255) == 224 and (_runtime_bytes_get(raw.octets, 1) & 255) == 0 and (_runtime_bytes_get(raw.octets, 2) & 255) == 0
    }
    return (_runtime_bytes_get(raw.octets, 0) & 255) == 255 and (_runtime_bytes_get(raw.octets, 1) & 255) == 2
}

function netip_addr_raw_is_interface_local_multicast(raw: NetipAddrRaw) -> boolean {
    if not raw.valid then { return false }
    if not raw.is6 then { return false }
    return (_runtime_bytes_get(raw.octets, 0) & 255) == 255 and (_runtime_bytes_get(raw.octets, 1) & 255) == 1
}

function netip_addr_raw_is_private(raw: NetipAddrRaw) -> boolean {
    let mutable r = raw
    if netip_is_v4_in6_raw(r) then {
        let mutable tail = bytes.new()
        let mutable i = 12
        while i < 16 {
            bytes.append(tail, _runtime_bytes_get(r.octets, i) & 255)
            i += 1
        }
        r = NetipAddrRaw(valid: true, is6: false, octets: tail, zone: "")
    }
    if not r.valid then { return false }
    if not r.is6 then {
        let a = _runtime_bytes_get(r.octets, 0) & 255
        let b = _runtime_bytes_get(r.octets, 1) & 255
        return a == 10 or (a == 172 and (b & 240) == 16) or (a == 192 and b == 168)
    }
    return ((_runtime_bytes_get(r.octets, 0) & 255) & 254) == 252
}

function netip_addr_raw_is_global_unicast(raw: NetipAddrRaw) -> boolean {
    let mutable r = raw
    if netip_is_v4_in6_raw(r) then {
        let mutable tail = bytes.new()
        let mutable i = 12
        while i < 16 {
            bytes.append(tail, _runtime_bytes_get(r.octets, i) & 255)
            i += 1
        }
        r = NetipAddrRaw(valid: true, is6: false, octets: tail, zone: "")
    }
    if not r.valid then { return false }
    if not r.is6 then {
        let a = _runtime_bytes_get(r.octets, 0) & 255
        let b = _runtime_bytes_get(r.octets, 1) & 255
        let c = _runtime_bytes_get(r.octets, 2) & 255
        let d = _runtime_bytes_get(r.octets, 3) & 255
        if (a == 0 and b == 0 and c == 0 and d == 0) or (a == 255 and b == 255 and c == 255 and d == 255) then { return false }
    }
    return (not netip_addr_raw_is_unspecified(r)) and (not netip_addr_raw_is_loopback(r)) and (not netip_addr_raw_is_multicast(r)) and (not netip_addr_raw_is_link_local_unicast(r))
}

// ------------------------------ exported Addr API

function netip_addr_is_valid(ip: IpAddress) -> boolean {
    return netip_decode(ip).valid
}

function netip_addr_is4_in6(ip: IpAddress) -> boolean {
    return netip_is_v4_in6_raw(netip_decode(ip))
}

function netip_addr_is4(ip: IpAddress) -> boolean {
    let raw = netip_decode(ip)
    return raw.valid and not raw.is6
}

function netip_addr_is6(ip: IpAddress) -> boolean {
    let raw = netip_decode(ip)
    return raw.valid and raw.is6
}

function netip_addr_bit_length(ip: IpAddress) -> integer {
    return netip_raw_bit_length(netip_decode(ip))
}

function netip_addr_string(ip: IpAddress) -> string {
    return netip_format_raw(netip_decode(ip))
}

function netip_addr_zone(ip: IpAddress) -> string {
    return netip_decode(ip).zone
}

function netip_addr_with_zone(ip: IpAddress, zone: string) -> IpAddress {
    let raw = netip_decode(ip)
    if not raw.valid then { return netip_to_ip(raw) }
    if not raw.is6 then { return ip }
    return netip_to_ip(NetipAddrRaw(valid: true, is6: true, octets: raw.octets, zone: zone))
}

function netip_addr_unmap(ip: IpAddress) -> IpAddress {
    let raw = netip_decode(ip)
    if netip_is_v4_in6_raw(raw) then {
        let mutable tail = bytes.new()
        let mutable i = 12
        while i < 16 {
            bytes.append(tail, _runtime_bytes_get(raw.octets, i) & 255)
            i += 1
        }
        return netip_to_ip(NetipAddrRaw(valid: true, is6: false, octets: tail, zone: ""))
    }
    return ip
}

function netip_addr_as4(ip: IpAddress) -> Bytes {
    let raw = netip_decode(ip)
    let out = bytes.new()
    if not raw.valid then { return out }
    if not raw.is6 then {
        return bytes.copy(raw.octets)
    }
    if netip_is_v4_in6_raw(raw) then {
        let mutable i = 12
        while i < 16 {
            bytes.append(out, _runtime_bytes_get(raw.octets, i) & 255)
            i += 1
        }
        return out
    }
    let mutable z = 0
    while z < 4 { bytes.append(out, 0); z += 1 }
    return out
}

function netip_addr_as16(ip: IpAddress) -> Bytes {
    let raw = netip_decode(ip)
    let out = bytes.new()
    if not raw.valid then {
        let mutable z = 0
        while z < 16 { bytes.append(out, 0); z += 1 }
        return out
    }
    if raw.is6 then { return bytes.copy(raw.octets) }
    let mutable i = 0
    while i < 10 { bytes.append(out, 0); i += 1 }
    bytes.append(out, 255)
    bytes.append(out, 255)
    bytes.append_bytes(out, raw.octets)
    return out
}

function netip_addr_as_slice(ip: IpAddress) -> Bytes {
    let raw = netip_decode(ip)
    if not raw.valid then { return bytes.new() }
    return bytes.copy(raw.octets)
}

function netip_addr_compare(first: IpAddress, second: IpAddress) -> integer {
    let a = netip_decode(first)
    let b = netip_decode(second)
    let la = netip_raw_bit_length(a)
    let lb = netip_raw_bit_length(b)
    if la < lb then { return -1 }
    if la > lb then { return 1 }
    if not a.valid then { return 0 }
    let count = bytes.length(a.octets)
    let mutable i = 0
    while i < count {
        let xa = _runtime_bytes_get(a.octets, i) & 255
        let xb = _runtime_bytes_get(b.octets, i) & 255
        if xa < xb then { return -1 }
        if xa > xb then { return 1 }
        i += 1
    }
    if a.is6 then {
        if a.zone < b.zone then { return -1 }
        if a.zone > b.zone then { return 1 }
    }
    return 0
}

function netip_addr_less(first: IpAddress, second: IpAddress) -> boolean {
    return netip_addr_compare(first, second) < 0
}

function netip_addr_next(ip: IpAddress) -> IpAddress {
    let raw = netip_decode(ip)
    if not raw.valid then { return ip }
    let out = bytes.copy(raw.octets)
    let mutable i = bytes.length(out) - 1
    let mutable carry = true
    while i >= 0 and carry {
        let v = (_runtime_bytes_get(out, i) & 255) + 1
        if v > 255 then {
            _runtime_bytes_set(out, i, 0)
        } else {
            _runtime_bytes_set(out, i, v)
            carry = false
        }
        i -= 1
    }
    if carry then { return IpAddress(text: "", family: IpFamily.ipv4) }
    return netip_to_ip(NetipAddrRaw(valid: true, is6: raw.is6, octets: out, zone: raw.zone))
}

function netip_addr_prev(ip: IpAddress) -> IpAddress {
    let raw = netip_decode(ip)
    if not raw.valid then { return ip }
    let out = bytes.copy(raw.octets)
    let mutable i = bytes.length(out) - 1
    let mutable borrow = true
    while i >= 0 and borrow {
        let v = (_runtime_bytes_get(out, i) & 255)
        if v == 0 then {
            _runtime_bytes_set(out, i, 255)
        } else {
            _runtime_bytes_set(out, i, v - 1)
            borrow = false
        }
        i -= 1
    }
    if borrow then { return IpAddress(text: "", family: IpFamily.ipv4) }
    return netip_to_ip(NetipAddrRaw(valid: true, is6: raw.is6, octets: out, zone: raw.zone))
}

function netip_addr_string_expanded(ip: IpAddress) -> string {
    let raw = netip_decode(ip)
    if not raw.valid then { return "invalid IP" }
    if not raw.is6 then { return netip_format_raw(raw) }
    let mutable sb = new_string_builder()
    let digits = "0123456789abcdef"
    let mutable i = 0
    while i < 8 {
        if i > 0 then { sb.append(":") }
        let g = ((_runtime_bytes_get(raw.octets, i * 2) & 255) << 8) | (_runtime_bytes_get(raw.octets, i * 2 + 1) & 255)
        sb.append_char(digits[(g >> 12) & 15])
        sb.append_char(digits[(g >> 8) & 15])
        sb.append_char(digits[(g >> 4) & 15])
        sb.append_char(digits[g & 15])
        i += 1
    }
    if raw.zone.length() > 0 then {
        sb.append("%")
        sb.append(raw.zone)
    }
    return sb.to_string()
}

function netip_addr_is_global_unicast(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_global_unicast(netip_decode(ip))
}

function netip_addr_is_interface_local_multicast(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_interface_local_multicast(netip_decode(ip))
}

function netip_addr_is_link_local_multicast(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_link_local_multicast(netip_decode(ip))
}

function netip_addr_is_link_local_unicast(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_link_local_unicast(netip_decode(ip))
}

function netip_addr_is_multicast(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_multicast(netip_decode(ip))
}

function netip_addr_is_private(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_private(netip_decode(ip))
}

function netip_addr_is_loopback(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_loopback(netip_decode(ip))
}

function netip_addr_is_unspecified(ip: IpAddress) -> boolean {
    return netip_addr_raw_is_unspecified(netip_decode(ip))
}

function netip_addr_append_binary(ip: IpAddress, existing: Bytes) -> Result<Bytes, Error> {
    let raw = netip_decode(ip)
    let out = bytes.copy(existing)
    if not raw.valid then { return Result.ok(value: out) }
    if not raw.is6 then {
        bytes.append_bytes(out, raw.octets)
        return Result.ok(value: out)
    }
    bytes.append_bytes(out, raw.octets)
    bytes.append_bytes(out, bytes.from_string(raw.zone))
    return Result.ok(value: out)
}

function netip_addr_marshal_binary(ip: IpAddress) -> Result<Bytes, Error> {
    return netip_addr_append_binary(ip, bytes.new())
}

function netip_addr_unmarshal_binary(data: Bytes) -> Result<IpAddress, Error> {
    let n = bytes.length(data)
    if n == 0 then { return Result.ok(value: IpAddress(text: "", family: IpFamily.ipv4)) }
    if n == 4 then { return Result.ok(value: netip_addr_from4(data)) }
    if n == 16 then { return Result.ok(value: netip_addr_from16(data)) }
    if n > 16 then {
        let raw = NetipAddrRaw(valid: true, is6: true, octets: bytes.slice(data, 0, 16), zone: netip_bytes_to_text(bytes.slice(data, 16, n)))
        return Result.ok(value: netip_to_ip(raw))
    }
    return Result.error(problem: netip_error("unexpected slice size"))
}

function netip_bytes_to_text(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function netip_addr_append_to(ip: IpAddress, existing: Bytes) -> Bytes {
    let raw = netip_decode(ip)
    if not raw.valid then { return existing }
    let out = bytes.copy(existing)
    bytes.append_bytes(out, bytes.from_string(netip_format_raw(raw)))
    return out
}

function netip_addr_append_text(ip: IpAddress, existing: Bytes) -> Result<Bytes, Error> {
    return Result.ok(value: netip_addr_append_to(ip, existing))
}

function netip_addr_marshal_text(ip: IpAddress) -> Result<Bytes, Error> {
    let raw = netip_decode(ip)
    if not raw.valid then { return Result.ok(value: bytes.new()) }
    return Result.ok(value: bytes.from_string(netip_format_raw(raw)))
}

function netip_addr_unmarshal_text(data: Bytes) -> Result<IpAddress, Error> {
    if bytes.length(data) == 0 then {
        return Result.ok(value: IpAddress(text: "", family: IpFamily.ipv4))
    }
    return netip_parse_addr(netip_bytes_to_text(data))
}

function netip_parse_addr(text: string) -> Result<IpAddress, Error> {
    let raw = netip_parse_text(text)
    if not raw.valid then {
        return Result.error(problem: netip_error("netip.ParseAddr(" + text + "): invalid IP address"))
    }
    return Result.ok(value: netip_to_ip(raw))
}

function netip_must_parse_addr(text: string) -> IpAddress {
    when netip_parse_addr(text) is {
        Result.ok(value: ip) => { return ip }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
    return IpAddress(text: "", family: IpFamily.ipv4)
}

function netip_addr_from4(data: Bytes) -> IpAddress {
    if bytes.length(data) != 4 then { return IpAddress(text: "", family: IpFamily.ipv4) }
    let raw = NetipAddrRaw(valid: true, is6: false, octets: bytes.copy(data), zone: "")
    return netip_to_ip(raw)
}

function netip_addr_from16(data: Bytes) -> IpAddress {
    if bytes.length(data) != 16 then { return IpAddress(text: "", family: IpFamily.ipv4) }
    let raw = NetipAddrRaw(valid: true, is6: true, octets: bytes.copy(data), zone: "")
    return netip_to_ip(raw)
}

function netip_addr_from_slice(data: Bytes) -> IpAddress {
    if bytes.length(data) == 4 then { return netip_addr_from4(data) }
    if bytes.length(data) == 16 then { return netip_addr_from16(data) }
    return IpAddress(text: "", family: IpFamily.ipv4)
}

function netip_ipv4_unspecified() -> IpAddress {
    return netip_addr_from4(netip_zeros(4))
}

function netip_ipv6_unspecified() -> IpAddress {
    return netip_addr_from16(netip_zeros(16))
}

function netip_ipv6_loopback() -> IpAddress {
    let out = netip_zeros(16)
    _runtime_bytes_set(out, 15, 1)
    return netip_addr_from16(out)
}

function netip_ipv6_link_local_all_nodes() -> IpAddress {
    let out = netip_zeros(16)
    _runtime_bytes_set(out, 0, 255)
    _runtime_bytes_set(out, 1, 2)
    _runtime_bytes_set(out, 15, 1)
    return netip_addr_from16(out)
}

function netip_ipv6_link_local_all_routers() -> IpAddress {
    let out = netip_zeros(16)
    _runtime_bytes_set(out, 0, 255)
    _runtime_bytes_set(out, 1, 2)
    _runtime_bytes_set(out, 15, 2)
    return netip_addr_from16(out)
}

// ------------------------------ prefixes

function netip_prefix_from(ip: IpAddress, bits: integer) -> NetipPrefix {
    let raw = netip_decode(ip)
    if not raw.valid or bits < 0 or bits > netip_raw_bit_length(raw) then {
        return NetipPrefix(addr: ip, bits: -1, valid: false)
    }
    let clean = NetipAddrRaw(valid: true, is6: raw.is6, octets: raw.octets, zone: "")
    return NetipPrefix(addr: netip_to_ip(clean), bits: bits, valid: true)
}

function netip_addr_prefix(ip: IpAddress, bits: integer) -> Result<NetipPrefix, Error> {
    let raw = netip_decode(ip)
    if not raw.valid then {
        return Result.ok(value: NetipPrefix(addr: ip, bits: -1, valid: false))
    }
    if bits < 0 then { return Result.error(problem: netip_error("negative Prefix bits")) }
    if bits > netip_raw_bit_length(raw) then {
        let mutable mut_family = "4"
        if raw.is6 then { mut_family = "6" }
        return Result.error(problem: netip_error("prefix length " + string(bits) + " too large for IPv" + mut_family))
    }
    return Result.ok(value: netip_prefix_from(ip, bits))
}

function netip_prefix_addr(prefix: NetipPrefix) -> IpAddress {
    return prefix.addr
}

function netip_prefix_bits(prefix: NetipPrefix) -> integer {
    if not prefix.valid then { return -1 }
    return prefix.bits
}

function netip_prefix_is_valid(prefix: NetipPrefix) -> boolean {
    if not prefix.valid then { return false }
    let raw = netip_decode(prefix.addr)
    return raw.valid and prefix.bits >= 0 and prefix.bits <= netip_raw_bit_length(raw)
}

function netip_prefix_is_single_ip(prefix: NetipPrefix) -> boolean {
    if not prefix.valid then { return false }
    let raw = netip_decode(prefix.addr)
    return raw.valid and prefix.bits == netip_raw_bit_length(raw)
}

function netip_prefix_masked(prefix: NetipPrefix) -> NetipPrefix {
    if not netip_prefix_is_valid(prefix) then {
        return NetipPrefix(addr: IpAddress(text: "", family: IpFamily.ipv4), bits: -1, valid: false)
    }
    let raw = netip_decode(prefix.addr)
    let out = bytes.copy(raw.octets)
    let total_bits = netip_raw_bit_length(raw)
    let mutable bit_index = 0
    while bit_index < total_bits {
        let byte_index = bit_index / 8
        let bit_in_byte = 7 - (bit_index % 8)
        if bit_index >= prefix.bits then {
            let old = _runtime_bytes_get(out, byte_index) & 255
            _runtime_bytes_set(out, byte_index, old & ~(1 << bit_in_byte))
        }
        bit_index += 1
    }
    return NetipPrefix(addr: netip_to_ip(NetipAddrRaw(valid: true, is6: raw.is6, octets: out, zone: "")), bits: prefix.bits, valid: true)
}

function netip_prefix_contains(prefix: NetipPrefix, ip: IpAddress) -> boolean {
    if not netip_prefix_is_valid(prefix) then { return false }
    let raw = netip_decode(ip)
    if not raw.valid or raw.zone.length() > 0 then { return false }
    let p_raw = netip_decode(prefix.addr)
    if p_raw.is6 != raw.is6 then { return false }
    if netip_raw_bit_length(p_raw) != netip_raw_bit_length(raw) then { return false }
    let masked = netip_decode(netip_prefix_masked(prefix).addr)
    let mutable bit_index = 0
    while bit_index < prefix.bits {
        let byte_index = bit_index / 8
        let mask = 1 << (7 - (bit_index % 8))
        let a = (_runtime_bytes_get(masked.octets, byte_index) & 255) & mask
        let b = (_runtime_bytes_get(raw.octets, byte_index) & 255) & mask
        if a != b then { return false }
        bit_index += 1
    }
    return true
}

function netip_prefix_overlaps(prefix: NetipPrefix, other: NetipPrefix) -> boolean {
    if not netip_prefix_is_valid(prefix) or not netip_prefix_is_valid(other) then { return false }
    let a = netip_decode(prefix.addr)
    let b = netip_decode(other.addr)
    if a.is6 != b.is6 then { return false }
    let mutable min_bits = prefix.bits
    if other.bits < min_bits then { min_bits = other.bits }
    let masked_a = netip_decode(netip_prefix_masked(prefix).addr)
    let masked_b = netip_decode(netip_prefix_masked(other).addr)
    let mutable bit_index = 0
    while bit_index < min_bits {
        let byte_index = bit_index / 8
        let mask = 1 << (7 - (bit_index % 8))
        if ((_runtime_bytes_get(masked_a.octets, byte_index) & 255) & mask) != ((_runtime_bytes_get(masked_b.octets, byte_index) & 255) & mask) then {
            return false
        }
        bit_index += 1
    }
    return true
}

function netip_prefix_compare(first: NetipPrefix, second: NetipPrefix) -> integer {
    let ma = netip_prefix_masked(first)
    let mb = netip_prefix_masked(second)
    let c = netip_addr_compare(ma.addr, mb.addr)
    if c != 0 then { return c }
    let ba = netip_prefix_bits(first)
    let bb = netip_prefix_bits(second)
    if ba < bb then { return -1 }
    if ba > bb then { return 1 }
    return netip_addr_compare(first.addr, second.addr)
}

function netip_prefix_string(prefix: NetipPrefix) -> string {
    if not netip_prefix_is_valid(prefix) then { return "invalid Prefix" }
    return netip_format_raw(netip_decode(prefix.addr)) + "/" + string(prefix.bits)
}

function netip_prefix_append_to(prefix: NetipPrefix, existing: Bytes) -> Bytes {
    if not netip_prefix_is_valid(prefix) then { return existing }
    let out = bytes.copy(existing)
    bytes.append_bytes(out, bytes.from_string(netip_prefix_string(prefix)))
    return out
}

function netip_prefix_append_text(prefix: NetipPrefix, existing: Bytes) -> Result<Bytes, Error> {
    return Result.ok(value: netip_prefix_append_to(prefix, existing))
}

function netip_prefix_marshal_text(prefix: NetipPrefix) -> Result<Bytes, Error> {
    if not netip_prefix_is_valid(prefix) then { return Result.ok(value: bytes.new()) }
    return Result.ok(value: bytes.from_string(netip_prefix_string(prefix)))
}

function netip_prefix_unmarshal_text(data: Bytes) -> Result<NetipPrefix, Error> {
    if bytes.length(data) == 0 then {
        return Result.ok(value: NetipPrefix(addr: IpAddress(text: "", family: IpFamily.ipv4), bits: -1, valid: false))
    }
    return netip_parse_prefix(netip_bytes_to_text(data))
}

function netip_parse_bits_text(text: string) -> integer {
    if text.length() == 0 or text.length() > 3 then { return -1 }
    if text.length() > 1 and text[0] == '0' then { return -1 }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let d = (text[i] as integer) - 48
        if d < 0 or d > 9 then { return -1 }
        value = value * 10 + d
        i += 1
    }
    return value
}

function netip_parse_prefix(text: string) -> Result<NetipPrefix, Error> {
    let slash = strings.last_index(text, "/")
    let mutable slash_pos = -1
    when slash is {
        Option.some(value: pos) => { slash_pos = pos }
        Option.none => { return Result.error(problem: netip_error("netip.ParsePrefix(" + text + "): no '/'" )) }
    }
    let addr_text = text[from 0 until slash_pos]
    let bits_text = text[from slash_pos + 1 until text.length()]
    let raw = netip_parse_text(addr_text)
    if not raw.valid then {
        return Result.error(problem: netip_error("netip.ParsePrefix(" + text + "): invalid IP address"))
    }
    if raw.zone.length() > 0 then {
        return Result.error(problem: netip_error("netip.ParsePrefix(" + text + "): zone must be empty, not " + raw.zone))
    }
    let bits = netip_parse_bits_text(bits_text)
    if bits < 0 or bits > netip_raw_bit_length(raw) then {
        return Result.error(problem: netip_error("netip.ParsePrefix(" + text + "): prefix length out of range"))
    }
    return Result.ok(value: netip_prefix_from(netip_to_ip(raw), bits))
}

function netip_must_parse_prefix(text: string) -> NetipPrefix {
    when netip_parse_prefix(text) is {
        Result.ok(value: prefix) => { return prefix }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
    return NetipPrefix(addr: IpAddress(text: "", family: IpFamily.ipv4), bits: -1, valid: false)
}

function netip_prefix_append_binary(prefix: NetipPrefix, existing: Bytes) -> Result<Bytes, Error> {
    let mutable out = bytes.copy(existing)
    let addr = prefix.addr
    let raw = netip_decode(addr)
    if raw.valid and raw.is6 then {
        let clean = NetipAddrRaw(valid: true, is6: true, octets: raw.octets, zone: "")
        when netip_addr_append_binary(netip_to_ip(clean), out) is {
            Result.ok(value: extended) => { out = bytes.copy(extended) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        when netip_addr_append_binary(addr, out) is {
            Result.ok(value: extended) => { out = bytes.copy(extended) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let bits_value = netip_prefix_bits(prefix)
    bytes.append(out, bits_value & 255)
    return Result.ok(value: out)
}

function netip_prefix_marshal_binary(prefix: NetipPrefix) -> Result<Bytes, Error> {
    return netip_prefix_append_binary(prefix, bytes.new())
}

function netip_prefix_unmarshal_binary(data: Bytes) -> Result<NetipPrefix, Error> {
    let n = bytes.length(data)
    if n < 1 then { return Result.error(problem: netip_error("unexpected slice size")) }
    let addr_result = netip_addr_unmarshal_binary(bytes.slice(data, 0, n - 1))
    when addr_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addr) => {
            let bits = _runtime_bytes_get(data, n - 1) & 255
            return Result.ok(value: netip_prefix_from(addr, bits))
        }
    }
    return Result.error(problem: netip_error("unexpected slice size"))
}

// ------------------------------ address:port (uses network.SocketAddress)

function netip_addr_port_addr(ap: SocketAddress) -> IpAddress {
    return ap.ip
}

function netip_addr_port_port(ap: SocketAddress) -> integer {
    return ap.port
}

function netip_addr_port_is_valid(ap: SocketAddress) -> boolean {
    return netip_decode(ap.ip).valid
}

function netip_addr_port_string(ap: SocketAddress) -> string {
    let raw = netip_decode(ap.ip)
    if not raw.valid then { return "invalid AddrPort" }
    if not raw.is6 then {
        return netip_format_raw(raw) + ":" + string(ap.port)
    }
    return "[" + netip_format_raw(raw) + "]:" + string(ap.port)
}

function netip_addr_port_append_to(ap: SocketAddress, existing: Bytes) -> Bytes {
    let raw = netip_decode(ap.ip)
    if not raw.valid then { return existing }
    let out = bytes.copy(existing)
    bytes.append_bytes(out, bytes.from_string(netip_addr_port_string(ap)))
    return out
}

function netip_addr_port_append_text(ap: SocketAddress, existing: Bytes) -> Result<Bytes, Error> {
    return Result.ok(value: netip_addr_port_append_to(ap, existing))
}

function netip_addr_port_marshal_text(ap: SocketAddress) -> Result<Bytes, Error> {
    let raw = netip_decode(ap.ip)
    if not raw.valid then { return Result.ok(value: bytes.new()) }
    return Result.ok(value: bytes.from_string(netip_addr_port_string(ap)))
}

function netip_parse_port_text(text: string) -> integer {
    if text.length() == 0 or text.length() > 5 then { return -1 }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let d = (text[i] as integer) - 48
        if d < 0 or d > 9 then { return -1 }
        value = value * 10 + d
        i += 1
    }
    if value > 65535 then { return -1 }
    return value
}

function netip_parse_addr_port(text: string) -> Result<SocketAddress, Error> {
    if text.length() == 0 then {
        return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): empty string"))
    }
    let mutable host = ""
    let mutable port_text = ""
    if text[0] == '[' then {
        let close = strings.find(text, "]")
        let mutable close_pos = -1
        when close is {
            Option.some(value: pos) => { close_pos = pos }
            Option.none => { return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): missing ']'")) }
        }
        host = text[from 1 until close_pos]
        if close_pos + 1 >= text.length() or text[close_pos + 1] != ':' then {
            return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): missing port"))
        }
        port_text = text[from close_pos + 2 until text.length()]
        let raw = netip_parse_text(host)
        if not raw.valid or not raw.is6 then {
            return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): invalid IP address"))
        }
    } else {
        let colon = strings.last_index(text, ":")
        let mutable colon_pos = -1
        when colon is {
            Option.some(value: pos) => { colon_pos = pos }
            Option.none => { return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): missing port")) }
        }
        host = text[from 0 until colon_pos]
        port_text = text[from colon_pos + 1 until text.length()]
        let raw = netip_parse_text(host)
        if not raw.valid or raw.is6 then {
            return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): invalid IP address"))
        }
    }
    let port = netip_parse_port_text(port_text)
    if port < 0 then {
        return Result.error(problem: netip_error("netip.ParseAddrPort(" + text + "): invalid port"))
    }
    let raw = netip_parse_text(host)
    return Result.ok(value: SocketAddress(ip: netip_to_ip(raw), port: port))
}

function netip_must_parse_addr_port(text: string) -> SocketAddress {
    when netip_parse_addr_port(text) is {
        Result.ok(value: ap) => { return ap }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
    return SocketAddress(ip: IpAddress(text: "", family: IpFamily.ipv4), port: 0)
}

function netip_addr_port_append_binary(ap: SocketAddress, existing: Bytes) -> Result<Bytes, Error> {
    let mutable out = bytes.copy(existing)
    when netip_addr_append_binary(ap.ip, out) is {
        Result.ok(value: extended) => { out = bytes.copy(extended) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    bytes.append(out, ap.port & 255)
    bytes.append(out, (ap.port >> 8) & 255)
    return Result.ok(value: out)
}

function netip_addr_port_marshal_binary(ap: SocketAddress) -> Result<Bytes, Error> {
    return netip_addr_port_append_binary(ap, bytes.new())
}

function netip_addr_port_unmarshal_binary(data: Bytes) -> Result<SocketAddress, Error> {
    let n = bytes.length(data)
    if n < 2 then { return Result.error(problem: netip_error("unexpected slice size")) }
    let addr_result = netip_addr_unmarshal_binary(bytes.slice(data, 0, n - 2))
    when addr_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addr) => {
            let port = (_runtime_bytes_get(data, n - 2) & 255) | ((_runtime_bytes_get(data, n - 1) & 255) << 8)
            return Result.ok(value: SocketAddress(ip: addr, port: port))
        }
    }
    return Result.error(problem: netip_error("unexpected slice size"))
}

function netip_addr_port_unmarshal_text(data: Bytes) -> Result<SocketAddress, Error> {
    return netip_parse_addr_port(netip_bytes_to_text(data))
}

function netip_addr_port_compare(first: SocketAddress, second: SocketAddress) -> integer {
    let c = netip_addr_compare(first.ip, second.ip)
    if c != 0 then { return c }
    if first.port < second.port then { return -1 }
    if first.port > second.port then { return 1 }
    return 0
}

function netip_addr_port_from(ip: IpAddress, port: integer) -> SocketAddress {
    return SocketAddress(ip: ip, port: port)
}
