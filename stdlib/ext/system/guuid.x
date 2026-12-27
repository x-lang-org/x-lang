// X standard library: RFC 9562 / RFC 4122 UUID values (module guuid)
//
// Provides genuine UUID parsing, formatting, comparison, text marshaling,
// and v4 (random) / v7 (time-ordered) generation.  A UUID is stored as its
// 16 raw bytes.

module guuid

import bytes
import crypto
import errors
import hex
import parse
import strings
import time

record GuuidUuid {
    raw: Bytes,
}

function guuid_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function guuid_from_bytes(data: Bytes) -> Result<GuuidUuid, Error> {
    if bytes.length(data) != 16 then {
        return Result.error(problem: guuid_error("uuid: invalid length"))
    }
    return Result.ok(value: GuuidUuid(raw: bytes.copy(data)))
}

function guuid_hex_text(data: Bytes) -> string {
    return hex.encode(data)
}

function guuid_raw_from_text(text: string) -> Result<Bytes, Error> {
    let mutable clean = strings.trim(text)
    if clean.length() == 38 and clean[0] == '{' and clean[37] == '}' then {
        clean = clean[from 1 until 37]
    } else if clean.length() == 45 and strings.to_lower(clean[from 0 until 9]) == "urn:uuid:" then {
        clean = clean[from 9 until 45]
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < clean.length() {
        let ch = clean[i]
        if ch != '-' then {
            out.append_char(ch)
        } else if i != 8 and i != 13 and i != 18 and i != 23 then {
            return Result.error(problem: guuid_error("uuid: badly formed hexadecimal UUID string"))
        }
        i += 1
    }
    let digits = out.to_string()
    let mutable bad = false
    if digits.length() != 32 then { bad = true }
    let mutable k = 0
    while k < digits.length() and not bad {
        let code = digits[k] as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 70) or (code >= 97 and code <= 102)
        if not ok then { bad = true }
        k += 1
    }
    if bad then {
        return Result.error(problem: guuid_error("uuid: badly formed hexadecimal UUID string"))
    }
    when hex.decode(digits) is {
        Result.ok(value: data) => { return Result.ok(value: data) }
        Result.error(problem: e) => { return Result.error(problem: guuid_error("uuid: badly formed hexadecimal UUID string")) }
    }
}

function guuid_parse(text: string) -> Result<GuuidUuid, Error> {
    when guuid_raw_from_text(text) is {
        Result.ok(value: data) => { return Result.ok(value: GuuidUuid(raw: data)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function guuid_must_parse(text: string) -> GuuidUuid {
    when guuid_parse(text) is {
        Result.ok(value: u) => { return u }
        Result.error(problem: e) => { errors.panic("uuid.MustParse: " + e.message) }
    }
    return GuuidUuid(raw: bytes.new(16))
}

function guuid_nil() -> GuuidUuid {
    let mutable data = bytes.new(16)
    let mutable i = 0
    while i < 16 {
        bytes.append(data, 0)
        i += 1
    }
    return GuuidUuid(raw: data)
}

function guuid_max() -> GuuidUuid {
    let mutable data = bytes.new(16)
    let mutable i = 0
    while i < 16 {
        bytes.append(data, 255)
        i += 1
    }
    return GuuidUuid(raw: data)
}

function guuid_byte(raw: Bytes, index: integer) -> integer {
    when bytes.get(raw, index) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
}

function guuid_append_hex_wrapped(mutable out: Bytes, raw: Bytes) {
    let mutable i = 0
    while i < 16 {
        if i == 4 or i == 6 or i == 8 or i == 10 then {
            bytes.append(out, 45)
        }
        let high = guuid_byte(raw, i) >> 4
        let low = guuid_byte(raw, i) & 15
        let mutable high_ch = 48 + high
        if high >= 10 then { high_ch = 97 + high - 10 }
        let mutable low_ch = 48 + low
        if low >= 10 then { low_ch = 97 + low - 10 }
        bytes.append(out, high_ch)
        bytes.append(out, low_ch)
        i += 1
    }
}

function guuid_format(raw: Bytes) -> string {
    let mutable out = bytes.new(0)
    guuid_append_hex_wrapped(out, raw)
    when bytes.to_string(out) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function guuid_string(u: GuuidUuid) -> string {
    return guuid_format(u.raw)
}

function guuid_append_text(u: GuuidUuid, prefix: string) -> string {
    let mutable out = bytes.new(0)
    bytes.append_string(out, prefix)
    guuid_append_hex_wrapped(out, u.raw)
    when bytes.to_string(out) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return prefix }
    }
    return prefix
}

function guuid_compare(a: GuuidUuid, b: GuuidUuid) -> integer {
    return bytes.compare(a.raw, b.raw)
}

function guuid_marshal_text(u: GuuidUuid) -> string {
    return guuid_string(u)
}

function guuid_unmarshal_text(text: string) -> Result<GuuidUuid, Error> {
    return guuid_parse(text)
}

function guuid_set_version_variant(mutable raw: Bytes, version: integer) {
    if bytes.length(raw) > 6 then {
        let b6 = guuid_byte(raw, 6)
        bytes.set(raw, 6, (b6 & 15) | ((version & 15) << 4))
    }
    if bytes.length(raw) > 8 then {
        let b8 = guuid_byte(raw, 8)
        bytes.set(raw, 8, (b8 & 63) | 128)
    }
}

function guuid_new_v4() -> GuuidUuid {
    when crypto.random_bytes(16) is {
        Result.ok(value: data) => {
            let mutable raw = bytes.copy(data)
            guuid_set_version_variant(raw, 4)
            return GuuidUuid(raw: raw)
        }
        Result.error(problem: e) => { errors.panic("uuid.NewV4: " + e.message) }
    }
    return guuid_nil()
}

function guuid_new_v7() -> GuuidUuid {
    let mutable raw = bytes.new(16)
    let wall_ns = time.wall_ns()
    let ms = wall_ns / 1000000
    let mutable i = 0
    while i < 16 {
        bytes.append(raw, 0)
        i += 1
    }
    let mutable shift = 40
    let mutable index = 0
    while index < 6 {
        let byte_value = (ms >> shift) & 255
        bytes.set(raw, index, byte_value)
        shift -= 8
        index += 1
    }
    when crypto.random_bytes(10) is {
        Result.ok(value: rnd) => {
            let mutable j = 0
            while j < 10 {
                bytes.set(raw, 6 + j, guuid_byte(rnd, j))
                j += 1
            }
        }
        Result.error(problem: e) => { }
    }
    let b6 = guuid_byte(raw, 6)
    bytes.set(raw, 6, (b6 & 15) | 112)
    let b8 = guuid_byte(raw, 8)
    bytes.set(raw, 8, (b8 & 63) | 128)
    return GuuidUuid(raw: raw)
}

function guuid_new() -> GuuidUuid {
    return guuid_new_v4()
}
