// X standard library: Go unicode/utf16 compatibility (module goutf16)
//
// Implements Go's unicode/utf16 API over integer code-unit lists (uint16
// slices) and Unicode code points (runes).

module goutf16

constant GOUTF16_REPLACEMENT = 65533
constant GOUTF16_SURR1 = 55296
constant GOUTF16_SURR2 = 56320
constant GOUTF16_SURR3 = 57344
constant GOUTF16_SURR_SELF = 65536
constant GOUTF16_MAXRUNE = 1114111

record GoUtf16Pair {
    r1: integer,
    r2: integer,
}

function goutf16_is_surrogate(r: integer) -> boolean {
    return r >= GOUTF16_SURR1 and r < GOUTF16_SURR3
}

function goutf16_rune_len(r: integer) -> integer {
    if r < 0 then { return -1 }
    if r < GOUTF16_SURR1 then { return 1 }
    if r < GOUTF16_SURR3 then { return -1 }
    if r < GOUTF16_SURR_SELF then { return 1 }
    if r <= GOUTF16_MAXRUNE then { return 2 }
    return -1
}

function goutf16_decode_rune(r1: integer, r2: integer) -> integer {
    if r1 >= GOUTF16_SURR1 and r1 < GOUTF16_SURR2 and r2 >= GOUTF16_SURR2 and r2 < GOUTF16_SURR3 then {
        return (r1 - GOUTF16_SURR1) * 1024 + (r2 - GOUTF16_SURR2) + GOUTF16_SURR_SELF
    }
    return GOUTF16_REPLACEMENT
}

function goutf16_encode_rune(r: integer) -> GoUtf16Pair {
    if r < GOUTF16_SURR_SELF or r > GOUTF16_MAXRUNE then {
        return GoUtf16Pair(r1: GOUTF16_REPLACEMENT, r2: GOUTF16_REPLACEMENT)
    }
    let value = r - GOUTF16_SURR_SELF
    return GoUtf16Pair(r1: GOUTF16_SURR1 + (value >> 10), r2: GOUTF16_SURR2 + (value & 1023))
}

function goutf16_append_rune(a: [integer], r: integer) -> [integer] {
    let mutable out = a
    if r >= 0 and r < GOUTF16_SURR1 then {
        out.push(r)
    } else if r >= GOUTF16_SURR3 and r < GOUTF16_SURR_SELF then {
        out.push(r)
    } else if r >= GOUTF16_SURR_SELF and r <= GOUTF16_MAXRUNE then {
        let pair = goutf16_encode_rune(r)
        out.push(pair.r1)
        out.push(pair.r2)
    } else {
        out.push(GOUTF16_REPLACEMENT)
    }
    return out
}

function goutf16_encode(s: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < s.length() {
        out = goutf16_append_rune(out, s[i])
        i += 1
    }
    return out
}

function goutf16_decode(s: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < s.length() {
        let r = s[i]
        if r < GOUTF16_SURR1 or r >= GOUTF16_SURR3 then {
            out.push(r)
        } else if r < GOUTF16_SURR2 and i + 1 < s.length() and s[i + 1] >= GOUTF16_SURR2 and s[i + 1] < GOUTF16_SURR3 then {
            out.push(goutf16_decode_rune(r, s[i + 1]))
            i += 1
        } else {
            out.push(GOUTF16_REPLACEMENT)
        }
        i += 1
    }
    return out
}
