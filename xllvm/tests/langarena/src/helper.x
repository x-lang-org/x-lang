// LangArena shared helpers (ported from LangArena's C helper.c, MIT).
//
// LangArena validates implementations with 32-bit checksums, so every
// accumulation is masked with u32().  The RNG mirrors Helper_next_*:
// a 32-bit LCG seeded with 42 and reset before the warm-up and measured
// phases.

let mutable helper_last = 42

function u32(v: integer) -> integer {
    return v & 4294967295
}

function helper_reset() -> unit {
    helper_last = 42
}

function helper_next_int(max: integer) -> integer {
    helper_last = (helper_last * 3877 + 29573) % 139968
    return (helper_last * max) / 139968
}

function helper_next_int_range(from: integer, to: integer) -> integer {
    return helper_next_int(to - from + 1) + from
}

function helper_next_float(max: Float) -> Float {
    helper_last = (helper_last * 3877 + 29573) % 139968
    return max * (helper_last as Float) / 139968.0
}

// djb2 over a string; LangArena hashes character codes.
function checksum_string(v: string) -> integer {
    let mutable hash = 5381
    let n = v.length()
    let mutable i = 0
    while i < n {
        let c = v[i]
        hash = (hash * 33 + c) & 4294967295
        i = i + 1
    }
    return hash
}

function checksum_bytes(data: [integer], length: integer) -> integer {
    let mutable hash = 5381
    let mutable i = 0
    while i < length {
        hash = (hash * 33 + (data[i] & 255)) & 4294967295
        i = i + 1
    }
    return hash
}

function checksum_f64(v: Float) -> integer {
    return checksum_string(format_float(v, 7))
}

// Decimal text for a 32-bit checksum (LangArena prints checksums as %u).
function u32_string(v: integer) -> string {
    let u = v & 4294967295
    if u == 0 { return "0" }
    let digits = "0123456789"
    let mutable s = ""
    let mutable x = u
    while x > 0 {
        let d = x % 10
        s = digits.substring(d, d + 1) + s
        x = x / 10
    }
    return s
}

function print_checksum(v: integer) -> unit {
    println(u32_string(v))
}
