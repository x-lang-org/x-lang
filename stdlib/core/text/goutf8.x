// X standard library: Go unicode/utf8 compatibility (module goutf8)
//
// Implements Go's unicode/utf8 public API over X Bytes (byte slices) and
// strings (Unicode scalar sequences): decoding/encoding, validity checks,
// rune counting and classification.

module goutf8

import bytes
import utf8

constant GOUTF8_RUNESELF = 128
constant GOUTF8_RUNEERROR = 65533
constant GOUTF8_MAXRUNE = 1114111
constant GOUTF8_UTFMAX = 4

record GoUtf8RuneSize {
    rune: integer,
    size: integer,
}

function goutf8_rune_width(r: integer) -> integer {
    if r < 0 or r > 1114111 then { return 0 }
    if r >= 55296 and r <= 57343 then { return 0 }
    if r < 128 then { return 1 }
    if r < 2048 then { return 2 }
    if r < 65536 then { return 3 }
    return 4
}

function goutf8_valid_rune(r: integer) -> boolean {
    return goutf8_rune_width(r) > 0
}

function goutf8_rune_len(r: integer) -> integer {
    let w = goutf8_rune_width(r)
    if w == 0 then { return -1 }
    return w
}

function goutf8_rune_start(b: integer) -> boolean {
    return (b & 192) != 128
}

function goutf8_encode_text(r: integer) -> string {
    let mutable code = r
    if goutf8_rune_width(code) == 0 then { code = GOUTF8_RUNEERROR }
    let mutable out = new_string_builder()
    out.append_char(code as character)
    return out.to_string()
}

function goutf8_encode_rune(p: Bytes, r: integer) -> integer {
    let mutable code = r
    if goutf8_rune_width(code) == 0 then { code = GOUTF8_RUNEERROR }
    bytes.append_string(p, goutf8_encode_text(code))
    return goutf8_rune_width(code)
}

function goutf8_append_rune(p: Bytes, r: integer) -> Bytes {
    let out = bytes.copy(p)
    let ignored = goutf8_encode_rune(out, r)
    return out
}

function goutf8_byte_at(p: Bytes, index: integer) -> integer {
    return _runtime_bytes_get(p, index)
}

function goutf8_is_cont_byte(b: integer) -> boolean {
    return b >= 128 and b <= 191
}

function goutf8_decode_at(p: Bytes, offset: integer) -> GoUtf8RuneSize {
    let count = bytes.length(p)
    if offset < 0 or offset >= count then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 0)
    }
    let b0 = goutf8_byte_at(p, offset)
    if b0 < 128 then { return GoUtf8RuneSize(rune: b0, size: 1) }
    if b0 >= 194 and b0 <= 223 then {
        if offset + 1 >= count then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let b1 = goutf8_byte_at(p, offset + 1)
        if not goutf8_is_cont_byte(b1) then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let code = (b0 - 192) * 64 + (b1 - 128)
        return GoUtf8RuneSize(rune: code, size: 2)
    }
    if b0 >= 224 and b0 <= 239 then {
        if offset + 2 >= count then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let b1 = goutf8_byte_at(p, offset + 1)
        let b2 = goutf8_byte_at(p, offset + 2)
        let mutable ok = goutf8_is_cont_byte(b1) and goutf8_is_cont_byte(b2)
        if b0 == 224 and b1 < 160 then { ok = false }
        if b0 == 237 and b1 >= 160 then { ok = false }
        if not ok then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let code = (b0 - 224) * 4096 + (b1 - 128) * 64 + (b2 - 128)
        return GoUtf8RuneSize(rune: code, size: 3)
    }
    if b0 >= 240 and b0 <= 244 then {
        if offset + 3 >= count then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let b1 = goutf8_byte_at(p, offset + 1)
        let b2 = goutf8_byte_at(p, offset + 2)
        let b3 = goutf8_byte_at(p, offset + 3)
        let mutable ok = goutf8_is_cont_byte(b1) and goutf8_is_cont_byte(b2) and goutf8_is_cont_byte(b3)
        if b0 == 240 and b1 < 144 then { ok = false }
        if b0 == 244 and b1 >= 144 then { ok = false }
        if not ok then { return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1) }
        let code = (b0 - 240) * 262144 + (b1 - 128) * 4096 + (b2 - 128) * 64 + (b3 - 128)
        return GoUtf8RuneSize(rune: code, size: 4)
    }
    return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1)
}

function goutf8_decode_rune(p: Bytes) -> GoUtf8RuneSize {
    if bytes.length(p) == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 0)
    }
    return goutf8_decode_at(p, 0)
}

function goutf8_decode_last_rune(p: Bytes) -> GoUtf8RuneSize {
    let count = bytes.length(p)
    if count == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 0)
    }
    let last = goutf8_byte_at(p, count - 1)
    if last < 128 then {
        return GoUtf8RuneSize(rune: last, size: 1)
    }
    let mutable start = count - 1
    let mutable steps = 0
    while start > 0 and steps < 3 and not goutf8_rune_start(goutf8_byte_at(p, start)) {
        start -= 1
        steps += 1
    }
    let decoded = goutf8_decode_at(p, start)
    if decoded.size > 0 and start + decoded.size == count then {
        return decoded
    }
    return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1)
}

function goutf8_decode_rune_in_string(s: string) -> GoUtf8RuneSize {
    if s.length() == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 0)
    }
    let code = s[0] as integer
    if goutf8_rune_width(code) == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1)
    }
    return GoUtf8RuneSize(rune: code, size: goutf8_rune_width(code))
}

function goutf8_decode_last_rune_in_string(s: string) -> GoUtf8RuneSize {
    if s.length() == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 0)
    }
    let code = s[s.length() - 1] as integer
    if goutf8_rune_width(code) == 0 then {
        return GoUtf8RuneSize(rune: GOUTF8_RUNEERROR, size: 1)
    }
    return GoUtf8RuneSize(rune: code, size: goutf8_rune_width(code))
}

function goutf8_full_rune(p: Bytes) -> boolean {
    let count = bytes.length(p)
    if count == 0 then { return false }
    let b0 = goutf8_byte_at(p, 0)
    if b0 < 128 then { return true }
    if b0 >= 194 and b0 <= 223 then { return count >= 2 }
    if b0 >= 224 and b0 <= 239 then { return count >= 3 }
    if b0 >= 240 and b0 <= 244 then { return count >= 4 }
    return true
}

function goutf8_full_rune_in_string(s: string) -> boolean {
    return s.length() > 0
}

function goutf8_rune_count(p: Bytes) -> integer {
    let count = bytes.length(p)
    let mutable index = 0
    let mutable total = 0
    while index < count {
        let decoded = goutf8_decode_at(p, index)
        if decoded.size == 0 then {
            index += 1
        } else {
            index += decoded.size
        }
        total += 1
    }
    return total
}

function goutf8_rune_count_in_string(s: string) -> integer {
    return s.length()
}

function goutf8_valid(p: Bytes) -> boolean {
    return utf8.is_valid(p)
}

function goutf8_valid_string(s: string) -> boolean {
    let mutable i = 0
    while i < s.length() {
        if not goutf8_valid_rune(s[i] as integer) then { return false }
        i += 1
    }
    return true
}
