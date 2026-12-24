// X standard library: WTF-8 / WTF-16LE / UTF-16LE helpers (module zunicode2)

module zunicode2

import bytes
import errors
import utf8

record ZigUnicodeWtf8Iterator {
    data: Bytes,
    pos: integer,
}

record ZigUnicodeWtf8View {
    data: Bytes,
}

record ZigUnicodeWtf16LeIterator {
    data: Bytes,
    pos: integer,
    pending_high: integer,
}

function zunicode2_byte_at(data: Bytes, index: integer) -> integer {
    if index < 0 or index >= bytes.length(data) then { return -1 }
    when bytes.get(data, index) is {
        Option.some(value: v) => { return v }
        Option.none => { return -1 }
    }
    return -1
}

function zunicode2_wtf8_encode(cp: integer) -> Bytes {
    let out = bytes.new()
    if cp < 0 or cp > 0x10ffff then { return out }
    if cp <= 0x7f then {
        bytes.append(out, cp)
    } else if cp <= 0x7ff then {
        bytes.append(out, 0xc0 | (cp >> 6))
        bytes.append(out, 0x80 | (cp & 0x3f))
    } else if cp <= 0xffff then {
        bytes.append(out, 0xe0 | (cp >> 12))
        bytes.append(out, 0x80 | ((cp >> 6) & 0x3f))
        bytes.append(out, 0x80 | (cp & 0x3f))
    } else {
        bytes.append(out, 0xf0 | (cp >> 18))
        bytes.append(out, 0x80 | ((cp >> 12) & 0x3f))
        bytes.append(out, 0x80 | ((cp >> 6) & 0x3f))
        bytes.append(out, 0x80 | (cp & 0x3f))
    }
    return out
}

function zunicode2_wtf8_decode(data: Bytes, offset: integer) -> (integer, integer) {
    let b0 = zunicode2_byte_at(data, offset)
    if b0 < 0 then { return (-1, offset) }
    if b0 < 0x80 then { return (b0, offset + 1) }
    if b0 >= 0xc2 and b0 <= 0xdf then {
        let b1 = zunicode2_byte_at(data, offset + 1)
        if b1 < 0x80 or b1 > 0xbf then { return (-1, offset + 1) }
        return (((b0 & 31) << 6) | (b1 & 63), offset + 2)
    }
    if b0 >= 0xe0 and b0 <= 0xef then {
        let b1 = zunicode2_byte_at(data, offset + 1)
        let b2 = zunicode2_byte_at(data, offset + 2)
        if b1 < 0x80 or b1 > 0xbf or b2 < 0x80 or b2 > 0xbf then { return (-1, offset + 1) }
        let cp = ((b0 & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
        if cp < 0x800 then { return (-1, offset + 1) }
        return (cp, offset + 3)
    }
    if b0 >= 0xf0 and b0 <= 0xf4 then {
        let b1 = zunicode2_byte_at(data, offset + 1)
        let b2 = zunicode2_byte_at(data, offset + 2)
        let b3 = zunicode2_byte_at(data, offset + 3)
        if b1 < 0x80 or b1 > 0xbf or b2 < 0x80 or b2 > 0xbf or b3 < 0x80 or b3 > 0xbf then { return (-1, offset + 1) }
        let cp = ((b0 & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
        if cp < 0x10000 or cp > 0x10ffff then { return (-1, offset + 1) }
        return (cp, offset + 4)
    }
    return (-1, offset + 1)
}

function zunicode2_utf8_decode3_allow_surrogate_half(data: Bytes, offset: integer) -> (integer, integer) {
    return zunicode2_wtf8_decode(data, offset)
}

function zunicode2_wtf8_validate_slice(data: Bytes) -> boolean {
    let mutable mut_pos = 0
    while mut_pos < bytes.length(data) {
        let (cp, next) = zunicode2_wtf8_decode(data, mut_pos)
        if cp < 0 then { return false }
        mut_pos = next
    }
    return true
}

function zunicode2_wtf8_view_init(data: Bytes) -> Result<ZigUnicodeWtf8View, Error> {
    if not zunicode2_wtf8_validate_slice(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid WTF-8 data"))
    }
    return Result.ok(value: ZigUnicodeWtf8View(data: data))
}
function zunicode2_wtf8_view_init_comptime(data: Bytes) -> Result<ZigUnicodeWtf8View, Error> {
    return zunicode2_wtf8_view_init(data)
}
function zunicode2_wtf8_view_init_unchecked(data: Bytes) -> ZigUnicodeWtf8View {
    return ZigUnicodeWtf8View(data: data)
}
function zunicode2_wtf8_view_iterator(view: ZigUnicodeWtf8View) -> ZigUnicodeWtf8Iterator {
    return ZigUnicodeWtf8Iterator(data: view.data, pos: 0)
}

function zunicode2_wtf8_iterator_next_codepoint(iter: ZigUnicodeWtf8Iterator) -> (integer, ZigUnicodeWtf8Iterator) {
    if iter.pos >= bytes.length(iter.data) then { return (-1, iter) }
    let (cp, next) = zunicode2_wtf8_decode(iter.data, iter.pos)
    return (cp, ZigUnicodeWtf8Iterator(data: iter.data, pos: next))
}
function zunicode2_wtf8_iterator_next_codepoint_slice(iter: ZigUnicodeWtf8Iterator) -> (Bytes, ZigUnicodeWtf8Iterator) {
    if iter.pos >= bytes.length(iter.data) then { return (bytes.new(0), iter) }
    let (cp, next) = zunicode2_wtf8_decode(iter.data, iter.pos)
    return (bytes.slice(iter.data, iter.pos, next), ZigUnicodeWtf8Iterator(data: iter.data, pos: next))
}
function zunicode2_wtf8_iterator_peek(iter: ZigUnicodeWtf8Iterator) -> Bytes {
    if iter.pos >= bytes.length(iter.data) then { return bytes.new(0) }
    let (cp, next) = zunicode2_wtf8_decode(iter.data, iter.pos)
    return bytes.slice(iter.data, iter.pos, next)
}
function zunicode2_wtf8_iterator_peek_codepoint(iter: ZigUnicodeWtf8Iterator) -> integer {
    if iter.pos >= bytes.length(iter.data) then { return -1 }
    let (cp, next) = zunicode2_wtf8_decode(iter.data, iter.pos)
    return cp
}

function zunicode2_wtf16_le_iterator_init(data: Bytes) -> ZigUnicodeWtf16LeIterator {
    return ZigUnicodeWtf16LeIterator(data: data, pos: 0, pending_high: -1)
}
function zunicode2_wtf16_unit_at(data: Bytes, pos: integer) -> integer {
    let lo = zunicode2_byte_at(data, pos)
    let hi = zunicode2_byte_at(data, pos + 1)
    if lo < 0 or hi < 0 then { return -1 }
    return lo | (hi << 8)
}
function zunicode2_wtf16_le_iterator_next_codepoint(iter: ZigUnicodeWtf16LeIterator) -> (integer, ZigUnicodeWtf16LeIterator) {
    if iter.pending_high >= 0 then {
        return (iter.pending_high, ZigUnicodeWtf16LeIterator(data: iter.data, pos: iter.pos, pending_high: -1))
    }
    let u = zunicode2_wtf16_unit_at(iter.data, iter.pos)
    if u < 0 then { return (-1, iter) }
    let mutable mut_next = iter.pos + 2
    if utf8.utf16_is_high_surrogate(u) then {
        let u2 = zunicode2_wtf16_unit_at(iter.data, mut_next)
        if u2 >= 0 and utf8.utf16_is_low_surrogate(u2) then {
            let cp = 0x10000 + ((u - 0xd800) << 10) + (u2 - 0xdc00)
            return (cp, ZigUnicodeWtf16LeIterator(data: iter.data, pos: mut_next + 2, pending_high: -1))
        }
        return (u, ZigUnicodeWtf16LeIterator(data: iter.data, pos: mut_next, pending_high: -1))
    }
    return (u, ZigUnicodeWtf16LeIterator(data: iter.data, pos: mut_next, pending_high: -1))
}

function zunicode2_calc_wtf8_len(units: [integer]) -> integer {
    let mutable mut_len = 0
    let mutable mut_i = 0
    while mut_i < units.length() {
        let u = units[mut_i]
        if utf8.utf16_is_high_surrogate(u) and mut_i + 1 < units.length() and utf8.utf16_is_low_surrogate(units[mut_i + 1]) then {
            mut_len = mut_len + 4
            mut_i = mut_i + 1
        } else if u >= 0 and u <= 0x7f then { mut_len = mut_len + 1 }
        else if u >= 0x80 and u <= 0x7ff then { mut_len = mut_len + 2 }
        else if u >= 0 and u <= 0xffff then { mut_len = mut_len + 3 }
        else { mut_len = mut_len + 4 }
        mut_i = mut_i + 1
    }
    return mut_len
}
function zunicode2_calc_wtf16_le_len(units: [integer]) -> integer {
    return units.length() * 2
}

function zunicode2_wtf16_le_to_wtf8(data: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable mut_iter = zunicode2_wtf16_le_iterator_init(data)
    while mut_iter.pos < bytes.length(data) {
        let (cp, next) = zunicode2_wtf16_le_iterator_next_codepoint(mut_iter)
        mut_iter = next
        if cp < 0 then { break }
        let enc = zunicode2_wtf8_encode(cp)
        bytes.append_bytes(out, enc)
    }
    return out
}
function zunicode2_wtf16_le_to_wtf8_alloc(data: Bytes) -> Bytes {
    return zunicode2_wtf16_le_to_wtf8(data)
}
function zunicode2_wtf16_le_to_wtf8_alloc_z(data: Bytes) -> Bytes {
    let out = zunicode2_wtf16_le_to_wtf8(data)
    bytes.append(out, 0)
    return out
}
function zunicode2_wtf16_le_to_wtf8_array_list(data: Bytes) -> Bytes {
    return zunicode2_wtf16_le_to_wtf8(data)
}

function zunicode2_wtf8_to_wtf16_le(data: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable mut_pos = 0
    while mut_pos < bytes.length(data) {
        let (cp, next) = zunicode2_wtf8_decode(data, mut_pos)
        mut_pos = next
        if cp < 0 then { continue }
        if cp <= 0xffff then {
            bytes.append(out, cp & 255)
            bytes.append(out, (cp >> 8) & 255)
        } else {
            let u = cp - 0x10000
            let hi = 0xd800 + (u >> 10)
            let lo = 0xdc00 + (u & 1023)
            bytes.append(out, hi & 255)
            bytes.append(out, (hi >> 8) & 255)
            bytes.append(out, lo & 255)
            bytes.append(out, (lo >> 8) & 255)
        }
    }
    return out
}
function zunicode2_wtf8_to_wtf16_le_alloc(data: Bytes) -> Bytes { return zunicode2_wtf8_to_wtf16_le(data) }
function zunicode2_wtf8_to_wtf16_le_alloc_z(data: Bytes) -> Bytes {
    let out = zunicode2_wtf8_to_wtf16_le(data)
    bytes.append(out, 0)
    bytes.append(out, 0)
    return out
}
function zunicode2_wtf8_to_wtf16_le_array_list(data: Bytes) -> Bytes { return zunicode2_wtf8_to_wtf16_le(data) }
function zunicode2_wtf8_to_wtf16_le_string_literal(data: Bytes) -> Bytes { return zunicode2_wtf8_to_wtf16_le(data) }

function zunicode2_append_scalar_utf8_lossy(out: Bytes, cp: integer) -> integer {
    let enc = zunicode2_wtf8_encode(cp)
    bytes.append_bytes(out, enc)
    return bytes.length(enc)
}
function zunicode2_wtf8_to_utf8_lossy(data: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable mut_pos = 0
    while mut_pos < bytes.length(data) {
        let (cp, next) = zunicode2_wtf8_decode(data, mut_pos)
        if cp < 0 then {
            let rep = bytes.from_string("\xef\xbf\xbd")
            bytes.append_bytes(out, rep)
            mut_pos = mut_pos + 1
        } else if utf8.utf16_is_high_surrogate(cp) then {
            if next < bytes.length(data) then {
                let (cp2, next2) = zunicode2_wtf8_decode(data, next)
                if utf8.utf16_is_low_surrogate(cp2) then {
                    let full = 0x10000 + ((cp - 0xd800) << 10) + (cp2 - 0xdc00)
                    let enc = zunicode2_wtf8_encode(full)
                    bytes.append_bytes(out, enc)
                    mut_pos = next2
                } else {
                    let rep = bytes.from_string("\xef\xbf\xbd")
                    bytes.append_bytes(out, rep)
                    mut_pos = next
                }
            } else {
                let rep = bytes.from_string("\xef\xbf\xbd")
                bytes.append_bytes(out, rep)
                mut_pos = next
            }
        } else if utf8.utf16_is_low_surrogate(cp) then {
            let rep = bytes.from_string("\xef\xbf\xbd")
            bytes.append_bytes(out, rep)
            mut_pos = next
        } else {
            let enc = zunicode2_wtf8_encode(cp)
            bytes.append_bytes(out, enc)
            mut_pos = next
        }
    }
    return out
}
function zunicode2_wtf8_to_utf8_lossy_alloc(data: Bytes) -> Bytes { return zunicode2_wtf8_to_utf8_lossy(data) }
function zunicode2_wtf8_to_utf8_lossy_alloc_z(data: Bytes) -> Bytes {
    let out = zunicode2_wtf8_to_utf8_lossy(data)
    bytes.append(out, 0)
    return out
}
