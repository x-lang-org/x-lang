// Shared JSON generation/parsing for the LangArena Json::* tasks.
// Values are emitted with `%.17g` (to_string on a Float), which round-trips
// to the same double that yyjson's shortest-form output parses to, so the
// column sums match the reference exactly.
import helper

external "c" function x_atof_range(arr: [integer], start: integer, end: integer) -> Float

let jc_cap = 6000000
let jc_text = array_filled_int(6000000, 0)
let mutable jc_len = 0
let jc_name_buf = array_filled_int(64, 0)

function jc_put_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        jc_text[jc_len + i] = s[i]
        i = i + 1
    }
    jc_len = jc_len + n
    return
}

function jc_put_int(v: integer) -> unit {
    jc_put_str(to_string_u32(v))
    return
}

function jc_put_f(v: Float) -> unit {
    jc_put_str(to_string(v))
    return
}

function jc_round8(v: Float) -> Float {
    return (v * 100000000.0).round() / 100000000.0
}

function jc_generate(n: integer) -> unit {
    jc_len = 0
    jc_put_str("{\"coordinates\":[")
    let mutable i = 0
    while i < n {
        let x = jc_round8(helper_next_float(1.0))
        let y = jc_round8(helper_next_float(1.0))
        let z = jc_round8(helper_next_float(1.0))
        let name_f = helper_next_float(1.0)
        let name_i = helper_next_int(10000)
        if i > 0 { jc_put_str(",") }
        jc_put_str("{\"x\":")
        jc_put_f(x)
        jc_put_str(",\"y\":")
        jc_put_f(y)
        jc_put_str(",\"z\":")
        jc_put_f(z)
        jc_put_str(",\"name\":\"")
        jc_put_str(format_float(name_f, 7))
        jc_put_str(" ")
        jc_put_int(name_i)
        jc_put_str("\",\"opts\":{\"1\":[1,true]}}")
        i = i + 1
    }
    jc_put_str("],\"info\":\"some info\"}")
    return
}

function jc_find(from: integer, s: string) -> integer {
    let n = s.length()
    let mutable i = from
    while i + n <= jc_len {
        let mutable ok = true
        let mutable j = 0
        while j < n && ok {
            if jc_text[i + j] != s[j] { ok = false }
            j = j + 1
        }
        if ok { return i }
        i = i + 1
    }
    return jc_len
}

function jc_num_end(start: integer) -> integer {
    let mutable e = start
    while e < jc_len && jc_text[e] != 44 && jc_text[e] != 125 {
        e = e + 1
    }
    return e
}

// Returns the per-run checksum (average of each column, djb2 of "%.7f").
function jc_parse(n: integer) -> integer {
    let mutable pos = jc_find(0, "\"coordinates\":[") + 15
    let mutable x_sum = 0.0
    let mutable y_sum = 0.0
    let mutable z_sum = 0.0
    let mutable i = 0
    while i < n {
        pos = jc_find(pos, "\"x\":") + 4
        let xe = jc_num_end(pos)
        x_sum = x_sum + x_atof_range(jc_text, pos, xe)
        pos = jc_find(xe, "\"y\":") + 4
        let ye = jc_num_end(pos)
        y_sum = y_sum + x_atof_range(jc_text, pos, ye)
        pos = jc_find(ye, "\"z\":") + 4
        let ze = jc_num_end(pos)
        z_sum = z_sum + x_atof_range(jc_text, pos, ze)
        pos = ze
        i = i + 1
    }
    let len = n as Float
    return (checksum_f64(x_sum / len) + checksum_f64(y_sum / len) +
            checksum_f64(z_sum / len)) & 4294967295
}
